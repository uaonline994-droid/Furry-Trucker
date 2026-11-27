package.path = "./?.lua;./?/init.lua;" .. package.path

local CameraIndex = require "furrytrucker.navigation.camera_index"
local AStar = require "furrytrucker.navigation.astar"
local ContractParser = require "furrytrucker.integration.contract_parser"
local terminals = require "furrytrucker.data.terminals"

local graph = { nodes = {} }
local function node(key, x, y, links)
    graph.nodes[key] = { key = key, x = x, y = y, z = 0, flags = 0, width = 0, links = links or {}, linkCosts = {} }
end
node(1, 0, 0, { 2, 4 })
node(2, 10, 0, { 3 })
node(3, 20, 0, {})
node(4, 0, 10, { 5 })
node(5, 20, 10, { 3 })
graph.nodes[1].linkCosts[2], graph.nodes[1].linkCosts[4] = 10, 10
graph.nodes[2].linkCosts[3] = 10
graph.nodes[4].linkCosts[5], graph.nodes[5].linkCosts[3] = 20, 10

local cameras = CameraIndex.new({ { 5, -5, 0, 5, 5, 0 } }, 20)
assert(cameras:distanceToEdge(0, 0, 10, 0, 3) == 0, "camera segment should intersect direct edge")
local route, meta = AStar.find(graph, 1, 3, {
    avoidCameras = true,
    cameraBuffer = 3,
    cameraIndex = cameras,
    maxExpanded = 100
})
assert(route and route[2].key == 4 and #route == 4, "A* should select the detour")
assert(meta.distance == 40, "route should use real edge lengths")

local rows = "{FF0000}6. Нефтевышка №1 -> Нефтезавод №1 [230 / 600]\n3. Лесопилка №2 -> Порт ЛС [355 / 700]"
local parsed = ContractParser.parse(rows, terminals)
assert(#parsed == 2, "two contract rows should parse")
assert(parsed[1].destination and parsed[1].destination.name == "Нефтезавод №1", "refinery should resolve")
assert(parsed[2].destination and parsed[2].destination.name == "Порт Лос-Сантос", "port alias should resolve")

print("Furry Trucker Lua smoke tests: PASS")
