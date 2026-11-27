local AStar = {}

local function distance(a, b)
    local dx, dy = a.x - b.x, a.y - b.y
    local dz = (a.z or 0) - (b.z or 0)
    return math.sqrt(dx * dx + dy * dy + dz * dz * 0.35)
end

-- Keep the heuristic conservative because the stored edge lengths are integer values
-- and the route cost may be discounted for highway/high-flow road classes.
local function heuristic(a, b)
    return distance(a, b) * 0.80
end

local function heapPush(heap, item)
    local i = #heap + 1
    heap[i] = item
    while i > 1 do
        local p = math.floor(i / 2)
        if heap[p].f <= item.f then break end
        heap[i], heap[p] = heap[p], heap[i]
        i = p
    end
end

local function heapPop(heap)
    local root = heap[1]
    local last = table.remove(heap)
    if #heap > 0 then
        heap[1] = last
        local i = 1
        while true do
            local l, r = i * 2, i * 2 + 1
            local smallest = i
            if l <= #heap and heap[l].f < heap[smallest].f then smallest = l end
            if r <= #heap and heap[r].f < heap[smallest].f then smallest = r end
            if smallest == i then break end
            heap[i], heap[smallest] = heap[smallest], heap[i]
            i = smallest
        end
    end
    return root
end

local function roadPenalty(node, opts)
    local penalty = 1.0
    local flags = node.flags or 0
    local traffic = math.floor(flags / 16) % 4
    local highway = math.floor(flags / 8192) % 2 == 1
    if opts.preferHighways and highway then penalty = penalty * 0.88 end
    if opts.preferHighways and not highway then penalty = penalty * 1.04 end
    if traffic == 0 then penalty = penalty * 1.04 end
    if traffic == 3 then penalty = penalty * 0.98 end
    if node.width and node.width > 0 then
        local width = node.width / 8
        if width < 3.0 then penalty = penalty * 1.14 end
    end
    return penalty
end

local function reconstruct(cameFrom, current, graph)
    local result = { graph.nodes[current] }
    while cameFrom[current] do
        current = cameFrom[current]
        table.insert(result, 1, graph.nodes[current])
    end
    return result
end

function AStar.find(graph, startKey, goalKey, opts)
    opts = opts or {}
    if not graph.nodes[startKey] or not graph.nodes[goalKey] then return nil, "Старт или финиш не привязан к дорожному узлу" end
    if startKey == goalKey then return { graph.nodes[startKey] }, { distance = 0, explored = 0 } end

    local open, cameFrom, gScore, closed = {}, {}, { [startKey] = 0 }, {}
    local start, goal = graph.nodes[startKey], graph.nodes[goalKey]
    heapPush(open, { key = startKey, f = heuristic(start, goal) })
    local explored = 0
    local maxExpanded = opts.maxExpanded or 60000

    while #open > 0 and explored < maxExpanded do
        local currentItem = heapPop(open)
        local currentKey = currentItem.key
        if not closed[currentKey] then
            if currentKey == goalKey then
                local path = reconstruct(cameFrom, currentKey, graph)
                local total = 0
                for i = 2, #path do
                    local a, b = path[i - 1], path[i]
                    total = total + ((a.linkCosts and a.linkCosts[b.key]) or distance(a, b))
                end
                return path, { distance = total, explored = explored }
            end

            closed[currentKey] = true
            explored = explored + 1
            local current = graph.nodes[currentKey]
            for _, neighborKey in ipairs(current.links) do
                local neighbor = graph.nodes[neighborKey]
                if neighbor and not closed[neighborKey] then
                    local blocked = false
                    local camDistance = math.huge
                    if (opts.avoidCameras or opts.softAvoid) and opts.cameraIndex then
                        camDistance = opts.cameraIndex:distanceToEdge(current.x, current.y, neighbor.x, neighbor.y, opts.cameraBuffer + 35)
                        blocked = opts.avoidCameras and not opts.softAvoid and camDistance <= opts.cameraBuffer
                    end
                    if not blocked then
                        local edgeLength = (current.linkCosts and current.linkCosts[neighborKey]) or distance(current, neighbor)
                        local cost = edgeLength * roadPenalty(neighbor, opts)
                        if opts.softAvoid and camDistance < (opts.cameraBuffer + 35) then
                            local proximity = math.max(0, opts.cameraBuffer + 35 - camDistance)
                            cost = cost + proximity * 7
                        end
                        local tentative = (gScore[currentKey] or math.huge) + cost
                        if tentative < (gScore[neighborKey] or math.huge) then
                            cameFrom[neighborKey] = currentKey
                            gScore[neighborKey] = tentative
                            local f = tentative + heuristic(neighbor, goal)
                            heapPush(open, { key = neighborKey, f = f })
                        end
                    end
                end
            end
        end
    end

    if explored >= maxExpanded then return nil, "Поиск остановлен: превышен лимит узлов" end
    return nil, opts.avoidCameras and "Безопасный маршрут не найден: все варианты пересекают отмеченные зоны" or "Маршрут не найден"
end

return AStar
