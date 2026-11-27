local RoadGraph = require "furrytrucker.navigation.road_graph"
local AStar = require "furrytrucker.navigation.astar"
local CameraIndex = require "furrytrucker.navigation.camera_index"
local cameraSegments = require "furrytrucker.data.camera_zones"

local RouteService = {}
RouteService.__index = RouteService

function RouteService.new(graphPath)
    local graph, err = RoadGraph.load(graphPath)
    local self = setmetatable({ graph = graph, loadError = err, cameras = CameraIndex.new(cameraSegments), current = nil }, RouteService)
    return self
end

function RouteService:calculate(startCoords, goalCoords, options)
    if not self.graph then return nil, self.loadError or "Дорожный граф не загружен" end
    options = options or {}
    local startKey, startGap = RoadGraph.nearest(self.graph, startCoords.x, startCoords.y, startCoords.z, options.snapDistance or 220)
    local goalKey, goalGap = RoadGraph.nearest(self.graph, goalCoords.x, goalCoords.y, goalCoords.z, options.snapDistance or 220)
    if not startKey or not goalKey then return nil, "Не удалось привязать точку к дороге. Проверь координаты и карту." end

    local path, meta = AStar.find(self.graph, startKey, goalKey, {
        avoidCameras = options.avoidCameras == true,
        softAvoid = options.softAvoid == true,
        cameraBuffer = options.cameraBuffer or 18,
        cameraIndex = self.cameras,
        preferHighways = options.preferHighways ~= false,
        maxExpanded = options.maxExpanded or 60000
    })
    if not path then return nil, meta end

    local result = {
        nodes = path,
        distance = meta.distance + (startGap or 0) + (goalGap or 0),
        networkDistance = meta.distance,
        explored = meta.explored,
        startGap = startGap,
        goalGap = goalGap,
        safe = options.avoidCameras == true and options.softAvoid ~= true,
        mode = options.softAvoid and "soft" or (options.avoidCameras and "camera-avoid" or "fastest"),
        createdAt = os.time(),
        destination = goalCoords
    }
    self.current = result
    return result
end

function RouteService:nearestCameraDistance(x, y)
    local best = math.huge
    for _, seg in ipairs(cameraSegments) do
        local ax, ay, bx, by = seg[1], seg[2], seg[4], seg[5]
        local dx, dy = bx - ax, by - ay
        local denom = dx * dx + dy * dy
        local t = 0
        if denom > 0 then t = math.max(0, math.min(1, ((x - ax) * dx + (y - ay) * dy) / denom)) end
        local px, py = ax + t * dx, ay + t * dy
        local ex, ey = x - px, y - py
        local d = math.sqrt(ex * ex + ey * ey)
        if d < best then best = d end
    end
    return best
end

function RouteService:drawCurrent(playerX, playerY, playerZ, color, width)
    if not self.current or not self.current.nodes then return end
    local nodes = self.current.nodes
    for i = 2, #nodes do
        local a, b = nodes[i - 1], nodes[i]
        local dax, day = a.x - playerX, a.y - playerY
        local dbx, dby = b.x - playerX, b.y - playerY
        if dax * dax + day * day < 850 * 850 or dbx * dbx + dby * dby < 850 * 850 then
            local sx1, sy1 = convert3DCoordsToScreen(a.x, a.y, a.z + 1.2)
            local sx2, sy2 = convert3DCoordsToScreen(b.x, b.y, b.z + 1.2)
            if isPointOnScreen(a.x, a.y, a.z, 1.0) or isPointOnScreen(b.x, b.y, b.z, 1.0) then
                renderDrawLine(sx1, sy1, sx2, sy2, width or 3, color or 0xFFF3C938)
            end
        end
    end
end

return RouteService
