from __future__ import annotations

import importlib.util
import struct
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("road_builder", ROOT / "tools" / "build_road_graph.py")
BUILDER = importlib.util.module_from_spec(SPEC)
sys.modules[SPEC.name] = BUILDER
SPEC.loader.exec_module(BUILDER)


class RoadGraphBuilderTests(unittest.TestCase):
    def write_node_file(self, folder: Path, area: int, target_area: int, x: int) -> None:
        header = struct.pack("<5I", 1, 1, 0, 0, 1)
        node = struct.pack("<IIhhhhHHHBBI", 0, 0, x, 0, 0, 0, 0, area, 0, 0, 1, 1)
        link = struct.pack("<HH", target_area, 0)
        filler = b"\xff\xff\x00\x00" * 192
        navi_link = struct.pack("<H", 0)
        link_length = bytes([120])
        (folder / f"NODES{area}.DAT").write_bytes(header + node + link + filler + navi_link + link_length)

    def test_cross_sector_link_and_length_are_preserved(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            folder = Path(temp)
            self.write_node_file(folder, 0, 1, 0)
            self.write_node_file(folder, 1, 0, 800)
            graph, _ = BUILDER.build_graph(folder)
            self.assertEqual(graph[0].links, [(65536, 120)])
            self.assertEqual(graph[65536].links, [(0, 120)])
            output = folder / "road_graph.csv"
            BUILDER.write_graph(graph, output)
            contents = output.read_text(encoding="utf-8")
            self.assertIn("0|0.000|0.000|0.000|0|1|1|65536:120", contents)


if __name__ == "__main__":
    unittest.main()
