local CameraIndex = {}
CameraIndex.__index = CameraIndex

local function min(a, b) return a < b and a or b end
local function max(a, b) return a > b and a or b end

local function pointSegmentDistance(px, py, ax, ay, bx, by)
    local dx, dy = bx - ax, by - ay
    local denom = dx * dx + dy * dy
    local t = 0
    if denom > 0 then t = ((px - ax) * dx + (py - ay) * dy) / denom end
    t = math.max(0, math.min(1, t))
    local qx, qy = ax + t * dx, ay + t * dy
    local ex, ey = px - qx, py - qy
    return math.sqrt(ex * ex + ey * ey)
end

local function orient(ax, ay, bx, by, cx, cy)
    return (bx - ax) * (cy - ay) - (by - ay) * (cx - ax)
end

local function intersects(ax, ay, bx, by, cx, cy, dx, dy)
    local o1 = orient(ax, ay, bx, by, cx, cy)
    local o2 = orient(ax, ay, bx, by, dx, dy)
    local o3 = orient(cx, cy, dx, dy, ax, ay)
    local o4 = orient(cx, cy, dx, dy, bx, by)
    local cross = ((o1 <= 0 and o2 >= 0) or (o1 >= 0 and o2 <= 0))
       and ((o3 <= 0 and o4 >= 0) or (o3 >= 0 and o4 <= 0))
    if not cross then return false end
    local overlapX = max(min(ax, bx), min(cx, dx)) <= min(max(ax, bx), max(cx, dx))
    local overlapY = max(min(ay, by), min(cy, dy)) <= min(max(ay, by), max(cy, dy))
    return overlapX and overlapY
end

local function segmentDistance(ax, ay, bx, by, cx, cy, dx, dy)
    if intersects(ax, ay, bx, by, cx, cy, dx, dy) then return 0 end
    return min(
        min(pointSegmentDistance(ax, ay, cx, cy, dx, dy), pointSegmentDistance(bx, by, cx, cy, dx, dy)),
        min(pointSegmentDistance(cx, cy, ax, ay, bx, by), pointSegmentDistance(dx, dy, ax, ay, bx, by))
    )
end

local function key(x, y, cell)
    return tostring(math.floor(x / cell)) .. ":" .. tostring(math.floor(y / cell))
end

function CameraIndex.new(segments, cellSize)
    local self = setmetatable({ segments = segments or {}, cellSize = cellSize or 220, grid = {} }, CameraIndex)
    for index, seg in ipairs(self.segments) do
        local x1, y1, x2, y2 = seg[1], seg[2], seg[4], seg[5]
        local left, right = math.floor(min(x1, x2) / self.cellSize), math.floor(max(x1, x2) / self.cellSize)
        local top, bottom = math.floor(min(y1, y2) / self.cellSize), math.floor(max(y1, y2) / self.cellSize)
        for gx = left, right do
            for gy = top, bottom do
                local ck = tostring(gx) .. ":" .. tostring(gy)
                self.grid[ck] = self.grid[ck] or {}
                self.grid[ck][#self.grid[ck] + 1] = index
            end
        end
    end
    return self
end

function CameraIndex:distanceToEdge(ax, ay, bx, by, radius)
    radius = radius or 40
    local seen, best = {}, math.huge
    local left = math.floor((min(ax, bx) - radius) / self.cellSize)
    local right = math.floor((max(ax, bx) + radius) / self.cellSize)
    local top = math.floor((min(ay, by) - radius) / self.cellSize)
    local bottom = math.floor((max(ay, by) + radius) / self.cellSize)
    for gx = left, right do
        for gy = top, bottom do
            local bucket = self.grid[tostring(gx) .. ":" .. tostring(gy)]
            if bucket then
                for _, index in ipairs(bucket) do
                    if not seen[index] then
                        seen[index] = true
                        local s = self.segments[index]
                        local d = segmentDistance(ax, ay, bx, by, s[1], s[2], s[4], s[5])
                        if d < best then best = d end
                    end
                end
            end
        end
    end
    return best
end

function CameraIndex:isEdgeBlocked(ax, ay, bx, by, safeRadius)
    return self:distanceToEdge(ax, ay, bx, by, safeRadius) <= safeRadius
end

return CameraIndex
