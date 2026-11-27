local Config = require "furrytrucker.core.config"
local RouteService = require "furrytrucker.navigation.route_service"
local ContractParser = require "furrytrucker.integration.contract_parser"
local terminals = require "furrytrucker.data.terminals"
local UI = require "furrytrucker.ui.dashboard"
local encoding = require "encoding"

encoding.default = "CP1251"
local u8 = encoding.UTF8

local App = {
    started = false,
    state = {
        menuOpen = false,
        hudVisible = true,
        page = "overview",
        contracts = {},
        selectedContract = nil,
        route = nil,
        routeMessage = "Дорожный граф ещё не подготовлен",
        routeStartedAt = nil,
        currentCoords = { x = 0, y = 0, z = 0 },
        vehicleName = "Пешком",
        vehicleModel = 0,
        vehicleSpeed = 0,
        vehicleHealth = 0,
        cameraDistance = nil,
        cameraAlert = false,
        deliveries = 0,
        income = 0,
        expenses = 0,
        lastEvent = "Ожидание игровых данных",
        graphReady = false,
        graphError = nil,
        lastRouteDistance = 0,
        lastRouteSafe = true,
        routeRemaining = nil,
        routeEtaMinutes = nil,
        routeDeviation = 0
    }
}

local function lower(value)
    value = tostring(value or ""):lower()
    local upper = { "А", "Б", "В", "Г", "Д", "Е", "Ё", "Ж", "З", "И", "Й", "К", "Л", "М", "Н", "О", "П", "Р", "С", "Т", "У", "Ф", "Х", "Ц", "Ч", "Ш", "Щ", "Ъ", "Ы", "Ь", "Э", "Ю", "Я" }
    local lowerChars = { "а", "б", "в", "г", "д", "е", "ё", "ж", "з", "и", "й", "к", "л", "м", "н", "о", "п", "р", "с", "т", "у", "ф", "х", "ц", "ч", "ш", "щ", "ъ", "ы", "ь", "э", "ю", "я" }
    for i, character in ipairs(upper) do value = value:gsub(character, lowerChars[i]) end
    return value
end

local function currentCoords()
    if not PLAYER_PED or not doesCharExist(PLAYER_PED) then return nil end
    local x, y, z = getCharCoordinates(PLAYER_PED)
    return { x = x, y = y, z = z }
end

local function findTerminal(text, preferredKind)
    local value = lower(text)
    local best
    for _, terminal in ipairs(terminals) do
        if not preferredKind or terminal.kind == preferredKind or terminal.kind == "both" then
            for _, alias in ipairs(terminal.aliases or {}) do
                if value:find(lower(alias), 1, true) then
                    if not best or #alias > best.length then best = { terminal = terminal, length = #alias } end
                end
            end
        end
    end
    return best and best.terminal or nil
end

local function sendServerCommand(command)
    if sampIsAvailable and not sampIsAvailable() then return false end
    sampSendChat(command)
    return true
end

function App.setMenu(open)
    App.state.menuOpen = open == true
end

function App.toggleMenu()
    App.setMenu(not App.state.menuOpen)
end

function App.setRouteToCoords(target, label)
    local start = currentCoords()
    if not start then
        App.state.routeMessage = "Не удалось получить координаты персонажа"
        return false
    end
    if not App.routeService then
        App.state.routeMessage = "Навигационный модуль не инициализирован"
        return false
    end
    local options = {
        avoidCameras = App.config.avoid_cameras,
        softAvoid = App.config.route_mode == "soft",
        cameraBuffer = App.config.camera_buffer,
        preferHighways = App.config.prefer_highways
    }
    local route, err = App.routeService:calculate(start, target, options)
    if not route then
        App.state.routeMessage = err or "Маршрут не найден"
        App.state.route = nil
        return false
    end
    route.label = label or "Пользовательский маршрут"
    App.state.route = route
    App.state.routeStartedAt = os.time()
    App.state.lastRouteDistance = route.distance
    App.state.lastRouteSafe = route.safe
    App.state.routeMessage = string.format("Маршрут построен: %.2f км · проверено %d узлов", route.distance / 1000, route.explored)
    App.state.lastEvent = "Маршрут рассчитан"
    return true
end

function App.setRouteToContract(contract, leg)
    if not contract then
        App.state.routeMessage = "Сначала выбери контракт"
        return false
    end
    local terminal
    if leg == "delivery" then
        terminal = contract.destination or findTerminal(contract.destinationText, "delivery")
    else
        terminal = findTerminal(contract.source, "pickup")
    end
    if not terminal then
        App.state.routeMessage = "Для этой точки пока нет подтверждённых координат"
        return false
    end
    return App.setRouteToCoords({ x = terminal.x, y = terminal.y, z = terminal.z }, terminal.name)
end

function App.recalculateCurrentRoute()
    if not App.state.route then return false end
    local target = App.state.route.destination
    local label = App.state.route.label
    return App.setRouteToCoords(target, label)
end

function App.saveConfig()
    return Config.save(App.config)
end

function App.openContractBoard()
    -- The server dialog needs the mouse, so close the ImGui dashboard first.
    App.setMenu(false)
    return sendServerCommand("/tmenu")
end

function App.openContractAction(contract)
    if not contract then return false end
    App.state.lastEvent = "Выбран контракт #" .. tostring(contract.id) .. ". Подтверди взятие в игровом меню."
    return App.openContractBoard()
end

function App.clearRoute()
    App.state.route = nil
    App.state.routeRemaining = nil
    App.state.routeEtaMinutes = nil
    App.state.routeDeviation = 0
    App.state.routeStartedAt = nil
    App.state.routeMessage = "Маршрут очищен"
    if App.routeService then App.routeService.current = nil end
end

local function recordMoney(amount, expense)
    amount = tonumber(amount)
    if not amount or amount <= 0 then return end
    if expense then
        App.config.stats_expenses = (App.config.stats_expenses or 0) + amount
        App.state.expenses = App.config.stats_expenses
    else
        App.config.stats_income = (App.config.stats_income or 0) + amount
        App.state.income = App.config.stats_income
    end
    Config.save(App.config)
end

function App.onDialog(id, title, text)
    local decodedTitle = u8(tostring(title or ""))
    if tonumber(id) == 32700 or lower(decodedTitle):find("контракт", 1, true) then
        local decodedText = u8(tostring(text or ""))
        local parsed = ContractParser.parse(decodedText, terminals)
        if #parsed > 0 then
            App.state.contracts = parsed
            App.state.lastEvent = "Обновлён список контрактов: " .. #parsed
            if App.state.selectedContract then
                for _, contract in ipairs(parsed) do
                    if contract.id == App.state.selectedContract.id then App.state.selectedContract = contract end
                end
            end
        else
            App.state.lastEvent = "Открыто окно контрактов, формат списка требует проверки"
        end
    end
end

function App.onServerMessage(color, text)
    local message = u8(tostring(text or ""))
    local lowerMessage = lower(message)

    if lowerMessage:find("составил", 1, true) or lowerMessage:find("заработок", 1, true) then
        local amount = message:match("(%d[%d%s]*)%s*%$")
        if amount then
            amount = tonumber((amount:gsub("%s", "")))
            if amount then recordMoney(amount, false) end
        end
    elseif lowerMessage:find("штраф", 1, true) then
        local amount = message:match("(%d[%d%s]*)%s*%$")
        if amount then
            amount = tonumber((amount:gsub("%s", "")))
            if amount then recordMoney(amount, true) end
        end
    end

    if lowerMessage:find("успешно доставили груз", 1, true) or lowerMessage:find("доставили нелегальный груз", 1, true) then
        App.config.stats_deliveries = (App.config.stats_deliveries or 0) + 1
        App.state.deliveries = App.config.stats_deliveries
        Config.save(App.config)
        App.state.lastEvent = "Доставка завершена"
    end
end

local function registerCommands()
    sampRegisterChatCommand("ft.menu", function() App.toggleMenu() end)
    sampRegisterChatCommand("ft.hud", function() App.config.hud_enabled = not App.config.hud_enabled; Config.save(App.config) end)
    sampRegisterChatCommand("ft.version", function() sampAddChatMessage("{36C9F4}[FURRY TRUCKER] {FFFFFF}1.0.0 BETA", -1) end)
    sampRegisterChatCommand("ft.route", function() App.setRouteToContract(App.state.selectedContract, "pickup") end)
    sampRegisterChatCommand("ft.delivery", function() App.setRouteToContract(App.state.selectedContract, "delivery") end)
    sampRegisterChatCommand("ft.clear", function() App.clearRoute() end)
    sampRegisterChatCommand("ft.contracts", function() sendServerCommand("/tmenu") end)
    sampRegisterChatCommand("ft.load", function() sendServerCommand("/tload") end)
    sampRegisterChatCommand("ft.unload", function() sendServerCommand("/tunload") end)
    sampRegisterChatCommand("ft.help", function()
        sampAddChatMessage("{36C9F4}[FURRY TRUCKER] {FFFFFF}/ft.menu /ft.hud /ft.route /ft.delivery /ft.clear /ft.contracts /ft.load /ft.unload", -1)
    end)
end

function App.start()
    if App.started then return end
    App.started = true
    App.config = Config.load()
    App.state.income = App.config.stats_income or 0
    App.state.expenses = App.config.stats_expenses or 0
    App.state.deliveries = App.config.stats_deliveries or 0
    App.state.hudVisible = App.config.hud_enabled

    local graphPath = getWorkingDirectory() .. "\\furrytrucker\\data\\road_graph.csv"
    App.routeService = RouteService.new(graphPath)
    UI.syncSettings(App.config)
    App.state.graphReady = App.routeService.graph ~= nil
    App.state.graphError = App.routeService.loadError
    if not App.state.graphReady then App.state.routeMessage = App.state.graphError or "Дорожный граф не найден" end

    registerCommands()
    UI.register(App)
    App.state.lastEvent = "Furry Trucker 1.0.0 BETA запущен"
end

function App.update()
    if not App.started then return end
    App.state.hudVisible = App.config.hud_enabled

    local coords = currentCoords()
    if coords then
        App.state.currentCoords = coords
        local now = os.clock()
        if App.routeService and (not App.lastCameraCheck or now - App.lastCameraCheck >= 0.30) then
            App.lastCameraCheck = now
            App.state.cameraDistance = App.routeService:nearestCameraDistance(coords.x, coords.y)
            App.state.cameraAlert = App.state.cameraDistance <= (App.config.camera_buffer + 35)
        end
    end

    if App.state.route and coords and (not App.lastProgressCheck or os.clock() - App.lastProgressCheck >= 0.50) then
        App.lastProgressCheck = os.clock()
        local nodes = App.state.route.nodes or {}
        local nearestIndex, nearestDistance = nil, math.huge
        for index, node in ipairs(nodes) do
            local dx, dy = node.x - coords.x, node.y - coords.y
            local distance = dx * dx + dy * dy
            if distance < nearestDistance then nearestIndex, nearestDistance = index, distance end
        end
        if nearestIndex then
            App.state.routeDeviation = math.sqrt(nearestDistance)
            local remaining = 0
            for index = nearestIndex + 1, #nodes do
                local a, b = nodes[index - 1], nodes[index]
                remaining = remaining + ((a.linkCosts and a.linkCosts[b.key]) or math.sqrt((b.x-a.x)^2 + (b.y-a.y)^2 + ((b.z or 0)-(a.z or 0))^2 * 0.35))
            end
            App.state.routeRemaining = remaining
            local speed = math.max(10, App.config.average_speed or 42)
            App.state.routeEtaMinutes = remaining / (speed * (1000 / 60))
            if App.config.auto_recalculate and App.state.routeDeviation > 80
            and (not App.lastAutoRecalc or os.clock() - App.lastAutoRecalc > 6) then
                App.lastAutoRecalc = os.clock()
                local target = App.state.route.destination
                local label = App.state.route.label
                App.setRouteToCoords(target, label)
                App.state.lastEvent = "Маршрут перестроен после отклонения"
            end
        end
    end

    if isCharInAnyCar(PLAYER_PED) then
        local car = storeCarCharIsInNoSave(PLAYER_PED)
        if car and doesVehicleExist(car) then
            local model = getCarModel(car)
            App.state.vehicleModel = model
            App.state.vehicleName = getNameOfVehicleModel(model) or ("ID " .. tostring(model))
            App.state.vehicleSpeed = math.floor((getCarSpeed(car) or 0) * 180 + 0.5)
            App.state.vehicleHealth = math.floor(getCarHealth(car) or 0)
        end
    else
        App.state.vehicleName = "Пешком"
        App.state.vehicleModel = 0
        App.state.vehicleSpeed = 0
        App.state.vehicleHealth = 0
    end

    if App.state.route and coords and App.config.draw_route then
        App.routeService:drawCurrent(coords.x, coords.y, coords.z, 0xFFF3C938, 3)
    end

    if App.config.draw_camera_zones then
        -- Camera geometry is shown only as a diagnostic overlay; no server state is modified.
        for _, seg in ipairs(require "furrytrucker.data.camera_zones") do
            local sx1, sy1 = convert3DCoordsToScreen(seg[1], seg[2], seg[3])
            local sx2, sy2 = convert3DCoordsToScreen(seg[4], seg[5], seg[6])
            if isPointOnScreen(seg[1], seg[2], seg[3], 1.0) or isPointOnScreen(seg[4], seg[5], seg[6], 1.0) then
                renderDrawLine(sx1, sy1, sx2, sy2, 2, 0xFF736AFF)
            end
        end
    end
end

return App
