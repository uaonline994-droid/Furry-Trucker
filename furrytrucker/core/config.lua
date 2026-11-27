local Config = {}

local DEFAULTS = {
    hud_enabled = true,
    hud_edit_mode = false,
    hud_x = 28,
    hud_y = 120,
    hud_scale = 1.0,
    hud_alpha = 0.92,
    hud_compact = false,
    hud_show_camera_distance = true,
    hud_show_speed = true,
    hud_show_vehicle = true,
    menu_x = 0,
    menu_y = 0,
    avoid_cameras = true,
    camera_buffer = 18,
    prefer_highways = true,
    avoid_emergency_roads = true,
    route_color = 0xFF38C9F4,
    camera_color = 0xFFFF6A73,
    draw_route = true,
    draw_camera_zones = false,
    auto_recalculate = true,
    average_speed = 42,
    route_mode = "safe",
    stats_income = 0,
    stats_expenses = 0,
    stats_deliveries = 0,
    stats_experience = 0
}

local function trim(value)
    return (value:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function parseValue(value, default)
    if type(default) == "boolean" then return value == "true" or value == "1" end
    if type(default) == "number" then return tonumber(value) or default end
    return value
end

function Config.load()
    local data = {}
    for key, value in pairs(DEFAULTS) do data[key] = value end

    local folder = getWorkingDirectory() .. "\\config"
    if doesDirectoryExist and not doesDirectoryExist(folder) and createDirectory then createDirectory(folder) end
    local path = folder .. "\\furrytrucker.ini"
    local file = io.open(path, "r")
    if file then
        for line in file:lines() do
            local key, value = line:match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
            if key and DEFAULTS[key] ~= nil then
                data[key] = parseValue(trim(value), DEFAULTS[key])
            end
        end
        file:close()
    end

    data.hud_scale = math.max(0.65, math.min(1.5, tonumber(data.hud_scale) or 1.0))
    data.hud_alpha = math.max(0.35, math.min(1.0, tonumber(data.hud_alpha) or 0.92))
    data.camera_buffer = math.max(5, math.min(80, tonumber(data.camera_buffer) or 18))
    data.average_speed = math.max(10, math.min(120, tonumber(data.average_speed) or 42))
    return data
end

function Config.save(data)
    local folder = getWorkingDirectory() .. "\\config"
    if doesDirectoryExist and not doesDirectoryExist(folder) and createDirectory then createDirectory(folder) end
    local path = folder .. "\\furrytrucker.ini"
    local file, err = io.open(path, "w")
    if not file then return false, err end
    file:write("; Furry Trucker 1.0.0 BETA settings\n")
    for key, default in pairs(DEFAULTS) do
        local value = data[key]
        if value == nil then value = default end
        file:write(key, "=", tostring(value), "\n")
    end
    file:close()
    return true
end

Config.defaults = DEFAULTS
return Config
