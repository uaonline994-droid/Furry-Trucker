local RoadGraph = {}

local function splitPipe(line)
    local result = {}
    for value in (line .. "|"):gmatch("(.-)|") do
        result[#result + 1] = value
    end
    return result
end

local function cellKey(x, y, cell)
    return tostring(math.floor(x / cell)) .. ":" .. tostring(math.floor(y / cell))
end

function RoadGraph.load(path)
    local file, err = io.open(path, "r")
    if not file then return nil, "Не найден дорожный граф: " .. tostring(err) end

    local graph = { nodes = {}, count = 0, grid = {}, cellSize = 300 }
    local headerSeen = false

    for line in file:lines() do
        if line:sub(1, 1) == "#" then
            if line:find("FTRG1", 1, true) then headerSeen = true end
        elseif line ~= "" then
            local parts = splitPipe(line)
            if #parts >= 8 then
                local key = tonumber(parts[1])
                local x, y, z = tonumber(parts[2]), tonumber(parts[3]), tonumber(parts[4])
                local width, flags, flood = tonumber(parts[5]) or 0, tonumber(parts[6]) or 0, tonumber(parts[7]) or 0
                if key and x and y and z then
                    local node = { key = key, x = x, y = y, z = z, width = width, flags = flags, flood = flood, links = {}, linkCosts = {} }
                    for pair in tostring(parts[8]):gmatch("[^,]+") do
                        local target, length = pair:match("^(%d+):(%d+)$")
                        if target then
                            target, length = tonumber(target), tonumber(length)
                            node.links[#node.links + 1] = target
                            if length and length > 0 then node.linkCosts[target] = length end
                        else
                            local legacyTarget = tonumber(pair:match("^(%d+)$"))
                            if legacyTarget then node.links[#node.links + 1] = legacyTarget end
                        end
                    end
                    graph.nodes[key] = node
                    graph.count = graph.count + 1
                    local ck = cellKey(x, y, graph.cellSize)
                    graph.grid[ck] = graph.grid[ck] or {}
                    graph.grid[ck][#graph.grid[ck] + 1] = key
                end
            end
        end
    end
    file:close()

    if not headerSeen then return nil, "Файл дорожного графа имеет неизвестный формат" end
    if graph.count < 100 then return nil, "В дорожном графе слишком мало узлов: " .. graph.count end
    return graph
end

function RoadGraph.nearest(graph, x, y, z, maxDistance)
    local best, bestD2 = nil, (maxDistance or 150)^2
    -- Search expanding grid rings first; once a candidate is found, the full scan
    -- is avoided only when the ring's outer radius is already beyond the candidate.
    local cx, cy = math.floor(x / graph.cellSize), math.floor(y / graph.cellSize)
    local maxRing = math.ceil((maxDistance or 150) / graph.cellSize) + 1
    for ring = 0, maxRing do
        for gx = cx - ring, cx + ring do
            for gy = cy - ring, cy + ring do
                if ring == 0 or gx == cx - ring or gx == cx + ring or gy == cy - ring or gy == cy + ring then
                    local bucket = graph.grid[tostring(gx) .. ":" .. tostring(gy)]
                    if bucket then
                        for _, key in ipairs(bucket) do
                            local node = graph.nodes[key]
                            local dx, dy, dz = node.x - x, node.y - y, node.z - z
                            local d2 = dx * dx + dy * dy + dz * dz * 0.25
                            if d2 < bestD2 then best, bestD2 = key, d2 end
                        end
                    end
                end
            end
        end
        if best and ring * graph.cellSize > math.sqrt(bestD2) + graph.cellSize then break end
    end
    if not best then
        for key, node in pairs(graph.nodes) do
            local dx, dy, dz = node.x - x, node.y - y, node.z - z
            local d2 = dx * dx + dy * dy + dz * dz * 0.25
            if d2 < bestD2 then best, bestD2 = key, d2 end
        end
    end
    return best, best and math.sqrt(bestD2) or nil
end

return RoadGraph
