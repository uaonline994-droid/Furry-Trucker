#!/usr/bin/env python3
"""Build a compact Furry Trucker road graph from local GTA SA nodes*.dat files.

The script reads game data already present on the user's machine. It does not ship
or download GTA assets. File offsets follow the public open.mp path-node format docs.
"""
from __future__ import annotations

import argparse
import re
import struct
import sys
from dataclasses import dataclass
from pathlib import Path
from typing import Dict, List, Tuple

HEADER = struct.Struct("<5I")
NODE = struct.Struct("<IIhhhhHHHBBI")
LINK = struct.Struct("<HH")
NODE_SIZE = 28
NAVI_SIZE = 14

BOAT_FLAG = 1 << 7
EMERGENCY_ONLY_FLAG = 1 << 8
ROADBLOCK_MASK = (1 << 6) | (1 << 20) | (1 << 23)


@dataclass
class RoadNode:
    key: int
    area: int
    node_id: int
    x: float
    y: float
    z: float
    width: int
    flags: int
    flood: int
    link_id: int
    link_count: int
    links: List[Tuple[int, int]]


def node_key(area: int, node_id: int) -> int:
    return (area << 16) | node_id


def parse_nodes_file(path: Path) -> Tuple[Dict[int, RoadNode], bytes, int, int]:
    data = path.read_bytes()
    if len(data) < HEADER.size:
        raise ValueError(f"{path.name}: file is smaller than the 20-byte header")

    total_nodes, vehicle_nodes, pedestrian_nodes, navi_nodes, total_links = HEADER.unpack_from(data, 0)
    expected_nodes_end = HEADER.size + total_nodes * NODE_SIZE
    link_table_offset = expected_nodes_end + navi_nodes * NAVI_SIZE
    minimum_size = link_table_offset + total_links * LINK.size
    link_lengths_offset = link_table_offset + total_links * LINK.size + 768 + total_links * 2
    has_link_lengths = link_lengths_offset + total_links <= len(data)
    if total_nodes < vehicle_nodes or minimum_size > len(data):
        raise ValueError(
            f"{path.name}: inconsistent header/size; expected at least {minimum_size} bytes, got {len(data)}"
        )

    nodes: Dict[int, RoadNode] = {}
    link_meta: List[Tuple[int, int, int]] = []
    for index in range(vehicle_nodes):
        offset = HEADER.size + index * NODE_SIZE
        (_mem, _zero, sx, sy, sz, _heuristic, link_id, area, node_id,
         width, flood, flags) = NODE.unpack_from(data, offset)

        # Keep normal road traffic. Exclude boat-only, emergency-only and marked road-block paths.
        if flood != 1:
            continue
        if flags & BOAT_FLAG or flags & EMERGENCY_ONLY_FLAG or flags & ROADBLOCK_MASK:
            continue

        key = node_key(area, node_id)
        count = flags & 0x0F
        nodes[key] = RoadNode(
            key=key, area=area, node_id=node_id,
            x=sx / 8.0, y=sy / 8.0, z=sz / 8.0,
            width=width, flags=flags, flood=flood,
            link_id=link_id, link_count=count, links=[]
        )
        link_meta.append((key, link_id, count))

    for source_key, link_id, count in link_meta:
        source = nodes[source_key]
        for entry in range(link_id, link_id + count):
            target_area, target_node = LINK.unpack_from(data, link_table_offset + entry * LINK.size)
            target_key = node_key(target_area, target_node)
            # Keep cross-area targets; they are resolved after all sector files are loaded.
            if has_link_lengths:
                length = data[link_lengths_offset + entry]
            else:
                length = 0
            source.links.append((target_key, length))

    return nodes, data, vehicle_nodes, total_links


def build_graph(input_dir: Path) -> Tuple[Dict[int, RoadNode], List[str]]:
    files = sorted(
        (p for p in input_dir.iterdir() if p.is_file() and re.fullmatch(r"nodes\d+\.dat", p.name, re.I)),
        key=lambda p: int(re.search(r"nodes(\d+)", p.name, re.I).group(1))
    )
    if not files:
        raise FileNotFoundError(f"No nodes*.dat files found in {input_dir}")

    combined: Dict[int, RoadNode] = {}
    warnings: List[str] = []
    for path in files:
        try:
            nodes, _data, vehicle_count, link_count = parse_nodes_file(path)
            combined.update(nodes)
            warnings.append(f"{path.name}: vehicles={vehicle_count}, links={link_count}, usable_nodes={len(nodes)}")
        except Exception as exc:
            warnings.append(f"SKIPPED {path.name}: {exc}")

    if not combined:
        raise ValueError("No usable vehicle road nodes found. Check that the folder contains valid GTA SA nodes*.dat files.")

    # Remove edges whose target was excluded or not found in another area file.
    for node in combined.values():
        node.links = [(key, length) for key, length in node.links if key in combined]
    return combined, warnings


def write_graph(nodes: Dict[int, RoadNode], output: Path) -> None:
    output.parent.mkdir(parents=True, exist_ok=True)
    ordered = sorted(nodes.values(), key=lambda n: n.key)
    directed_edges = sum(len(n.links) for n in ordered)
    with output.open("w", encoding="utf-8", newline="\n") as file:
        file.write(f"#FTRG1|nodes={len(ordered)}|directed_edges={directed_edges}\n")
        file.write("#key|x|y|z|width|flags|flood|links\n")
        for node in ordered:
            links = ",".join(f"{target}:{length}" for target, length in node.links)
            file.write(
                f"{node.key}|{node.x:.3f}|{node.y:.3f}|{node.z:.3f}|"
                f"{node.width}|{node.flags}|{node.flood}|{links}\n"
            )


def main() -> int:
    parser = argparse.ArgumentParser(description="Build Furry Trucker's local GTA SA road graph")
    parser.add_argument("--input-dir", required=True, help="Folder containing extracted nodes0.dat ... nodes63.dat")
    parser.add_argument("--output", default="furrytrucker/data/road_graph.csv", help="Output graph file")
    args = parser.parse_args()

    input_dir = Path(args.input_dir).expanduser().resolve()
    output = Path(args.output).expanduser().resolve()
    if not input_dir.is_dir():
        print(f"ERROR: input directory does not exist: {input_dir}", file=sys.stderr)
        return 2

    try:
        nodes, log = build_graph(input_dir)
        write_graph(nodes, output)
    except Exception as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 1

    for line in log:
        print(line)
    print(f"Created: {output}")
    print(f"Usable road nodes: {len(nodes)}")
    print(f"Directed road links: {sum(len(n.links) for n in nodes.values())}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
