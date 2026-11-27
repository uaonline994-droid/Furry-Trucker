local imgui = require "mimgui"
local UI = {}
local appRef

local C = {
    bg = imgui.ImVec4(0.035, 0.055, 0.085, 0.98),
    panel = imgui.ImVec4(0.055, 0.085, 0.125, 1.00),
    panel2 = imgui.ImVec4(0.075, 0.115, 0.165, 1.00),
    border = imgui.ImVec4(0.12, 0.22, 0.30, 1.00),
    cyan = imgui.ImVec4(0.15, 0.78, 0.96, 1.00),
    cyanSoft = imgui.ImVec4(0.09, 0.40, 0.54, 1.00),
    text = imgui.ImVec4(0.88, 0.94, 0.98, 1.00),
    muted = imgui.ImVec4(0.46, 0.59, 0.69, 1.00),
    green = imgui.ImVec4(0.24, 0.85, 0.62, 1.00),
    orange = imgui.ImVec4(1.00, 0.66, 0.26, 1.00),
    red = imgui.ImVec4(1.00, 0.34, 0.39, 1.00)
}

local nav = {
    { id = "overview", label = "Обзор", glyph = "01" },
    { id = "contracts", label = "Контракты", glyph = "02" },
    { id = "navigation", label = "Навигация", glyph = "03" },
    { id = "statistics", label = "Статистика", glyph = "04" },
    { id = "settings", label = "Настройки", glyph = "05" }
}

local routeX = imgui.new.float(2601.9)
local routeY = imgui.new.float(-2205.4)
local routeZ = imgui.new.float(13.5)
local buffer = imgui.new.float(22.0)
local scale = imgui.new.float(1.0)
local alpha = imgui.new.float(0.92)
local hudX = imgui.new.float(32.0)
local hudY = imgui.new.float(118.0)
local routeAvoid = imgui.new.bool(true)
local routeSoft = imgui.new.bool(false)
local highways = imgui.new.bool(true)
local showCameras = imgui.new.bool(false)
local showDistance = imgui.new.bool(true)
local showSpeed = imgui.new.bool(true)
local showVehicle = imgui.new.bool(true)
local menuOpen = imgui.new.bool(false)
local hudPositionDirty = false
local lastHudPosition = nil

local function u8(s) return tostring(s or "") end
local function money(value)
    return string.format("$ %s", tostring(math.floor(tonumber(value) or 0)))
end
local function shortDistance(value)
    if not value then return "—" end
    if value >= 1000 then return string.format("%.2f км", value / 1000) end
    return string.format("%.0f м", value)
end
local function stylePush()
    imgui.PushStyleColor(imgui.Col.WindowBg, C.bg)
    imgui.PushStyleColor(imgui.Col.ChildBg, C.panel)
    imgui.PushStyleColor(imgui.Col.Border, C.border)
    imgui.PushStyleColor(imgui.Col.FrameBg, C.panel2)
    imgui.PushStyleColor(imgui.Col.FrameBgHovered, C.cyanSoft)
    imgui.PushStyleColor(imgui.Col.FrameBgActive, C.cyanSoft)
    imgui.PushStyleColor(imgui.Col.Button, C.panel2)
    imgui.PushStyleColor(imgui.Col.ButtonHovered, C.cyanSoft)
    imgui.PushStyleColor(imgui.Col.ButtonActive, C.cyan)
    imgui.PushStyleColor(imgui.Col.Header, C.cyanSoft)
    imgui.PushStyleColor(imgui.Col.HeaderHovered, C.cyanSoft)
    imgui.PushStyleColor(imgui.Col.HeaderActive, C.cyan)
    imgui.PushStyleColor(imgui.Col.Text, C.text)
    imgui.PushStyleVarFloat(imgui.StyleVar.WindowRounding, 12.0)
    imgui.PushStyleVarFloat(imgui.StyleVar.ChildRounding, 9.0)
    imgui.PushStyleVarFloat(imgui.StyleVar.FrameRounding, 6.0)
    imgui.PushStyleVarFloat(imgui.StyleVar.PopupRounding, 8.0)
end
local function stylePop()
    imgui.PopStyleVar(4)
    imgui.PopStyleColor(13)
end
local function title(text, sub)
    imgui.TextColored(C.cyan, u8(text))
    if sub then
        imgui.SameLine()
        imgui.TextColored(C.muted, u8(" / " .. sub))
    end
end
local function section(text)
    imgui.Spacing()
    imgui.TextColored(C.cyan, u8(text))
    imgui.Separator()
end
local function statCard(label, value, foot, width)
    imgui.BeginChild("##stat" .. label, imgui.ImVec2(width or 0, 86), true)
    imgui.TextColored(C.muted, u8(label))
    imgui.Spacing()
    imgui.TextColored(C.text, u8(value))
    if foot then imgui.TextColored(C.muted, u8(foot)) end
    imgui.EndChild()
end
local function action(label, callback, width)
    if imgui.Button(u8(label), imgui.ImVec2(width or 0, 32)) then callback() end
end
local function formatContract(contract)
    local destination = contract.destination and contract.destination.name or contract.destinationText or "точка не распознана"
    return string.format("#%s  %s  →  %s", tostring(contract.id or "?"), tostring(contract.source or "?"), tostring(destination))
end

local function drawOverview(app)
    title("ПАНЕЛЬ ВОДИТЕЛЯ", "Сводка текущей сессии")
    imgui.Spacing()
    local width = imgui.GetContentRegionAvail().x
    local cardWidth = (width - 24) / 3
    statCard("ВЫПОЛНЕНО ДОСТАВОК", tostring(app.state.deliveries or 0), "За всё время", cardWidth)
    imgui.SameLine()
    statCard("ДОХОД", money(app.state.income), "Зафиксированные выплаты", cardWidth)
    imgui.SameLine()
    statCard("РАСХОДЫ", money(app.state.expenses), "Штрафы и списания", cardWidth)
    imgui.Spacing()
    imgui.BeginChild("##overview_route", imgui.ImVec2(0, 156), true)
    title("ТЕКУЩАЯ НАВИГАЦИЯ")
    if app.state.route then
        imgui.TextColored(C.green, u8(app.state.route.label or "Маршрут построен"))
        imgui.Text(u8("Длина: " .. shortDistance(app.state.route.distance)))
        imgui.Text(u8("Проверено узлов: " .. tostring(app.state.route.explored or 0)))
        imgui.TextColored(app.state.route.safe and C.green or C.orange, app.state.route.safe and u8("Камеры исключены из маршрута") or u8("Маршрут без жёсткого обхода камер"))
        action("СБРОСИТЬ МАРШРУТ", function() app.clearRoute() end, 180)
    else
        imgui.TextColored(C.muted, u8(app.state.routeMessage or "Маршрут не построен"))
        imgui.TextColored(C.muted, u8("Открой «Навигация», чтобы задать точку назначения."))
    end
    imgui.EndChild()
    imgui.Spacing()
    imgui.BeginChild("##overview_vehicle", imgui.ImVec2(0, 112), true)
    title("СОСТОЯНИЕ ТРАНСПОРТА")
    imgui.Text(u8("Транспорт: " .. tostring(app.state.vehicleName or "Не определён")))
    imgui.SameLine()
    imgui.TextColored(C.cyan, u8("  " .. tostring(app.state.vehicleSpeed or 0) .. " км/ч"))
    imgui.Text(u8("Модель ID: " .. tostring(app.state.vehicleModel or 0) .. "   ·   Состояние: " .. tostring(app.state.vehicleHealth or 0)))
    imgui.EndChild()
    imgui.Spacing()
    imgui.TextColored(C.muted, u8("Последнее событие: " .. tostring(app.state.lastEvent or "—")))
end

local function drawContracts(app)
    title("ДОСКА КОНТРАКТОВ", "Выбор рейса")
    imgui.Spacing()
    action("ОБНОВИТЬ СПИСОК В ИГРЕ", function() app.openContractBoard() end, 240)
    imgui.SameLine()
    imgui.TextColored(C.muted, u8("Найдено: " .. tostring(#(app.state.contracts or {}))))
    imgui.Separator()
    if #app.state.contracts == 0 then
        imgui.Spacing()
        imgui.TextColored(C.muted, u8("Список пока пуст. Нажми «Обновить список в игре»."))
        return
    end
    imgui.BeginChild("##contract_list", imgui.ImVec2(0, 330), true)
    for index, contract in ipairs(app.state.contracts) do
        imgui.PushIDInt(tonumber(contract.id) or index)
        local selected = app.state.selectedContract and app.state.selectedContract.id == contract.id
        if imgui.Selectable(u8(formatContract(contract)), selected) then app.state.selectedContract = contract end
        imgui.TextColored(C.muted, u8(string.format("Груз: %s  ·  %s из %s т.  ·  %s", tostring(contract.cargo or "—"), tostring(contract.tonsCurrent or "?"), tostring(contract.tonsTotal or "?"), tostring(contract.company or "Компания не указана"))))
        if selected then
            action("МАРШРУТ ДО ПОГРУЗКИ", function() app.setRouteToContract(contract, "pickup") end, 190)
            imgui.SameLine()
            action("МАРШРУТ ДО ДОСТАВКИ", function() app.setRouteToContract(contract, "delivery") end, 190)
            imgui.SameLine()
            action("ОТКРЫТЬ ДЕЙСТВИЯ В ИГРЕ", function() app.openContractAction(contract) end, 190)
        end
        imgui.Separator()
        imgui.PopID()
    end
    imgui.EndChild()
    imgui.TextColored(C.muted, u8("Ставка и денежная награда показываются только если сервер передаёт их в диалоге."))
end

local function drawNavigation(app)
    title("МАРШРУТИЗАТОР", "A* · дорожный граф · зоны камер")
    imgui.Spacing()
    imgui.BeginChild("##graph_status", imgui.ImVec2(0, 76), true)
    imgui.TextColored(app.state.graphReady and C.green or C.orange, app.state.graphReady and u8("ДОРОЖНЫЙ ГРАФ ЗАГРУЖЕН") or u8("ДОРОЖНЫЙ ГРАФ НЕ НАЙДЕН"))
    imgui.TextColored(C.muted, u8(app.state.graphReady and (tostring(app.routeService.graph.count) .. " дорожных узлов") or tostring(app.state.graphError or "Собери граф из nodes*.dat")))
    imgui.EndChild()
    section("ТОЧКА НАЗНАЧЕНИЯ")
    imgui.TextColored(C.muted, u8("Координаты игровой карты X / Y / Z"))
    imgui.SetNextItemWidth(150)
    imgui.InputFloat("X", routeX, 1.0, 10.0, "%.2f")
    imgui.SameLine()
    imgui.SetNextItemWidth(150)
    imgui.InputFloat("Y", routeY, 1.0, 10.0, "%.2f")
    imgui.SameLine()
    imgui.SetNextItemWidth(120)
    imgui.InputFloat("Z", routeZ, 0.5, 5.0, "%.2f")
    if imgui.Button(u8("ПОСТРОИТЬ МАРШРУТ ОТ МОЕГО ПОЛОЖЕНИЯ"), imgui.ImVec2(330, 34)) then
        app.setRouteToCoords({ x = routeX[0], y = routeY[0], z = routeZ[0] }, "Пользовательская точка")
    end
    section("АЛГОРИТМ ПОИСКА")
    imgui.Checkbox(u8("Избегать отмеченные зоны камер"), routeAvoid)
    imgui.Checkbox(u8("Мягкий обход: минимизировать близость к камерам"), routeSoft)
    imgui.Checkbox(u8("Предпочитать скоростные дороги"), highways)
    imgui.SetNextItemWidth(280)
    imgui.SliderFloat(u8("Буфер камеры (метры)"), buffer, 5.0, 100.0, "%.0f м")
    if imgui.Button(u8("ПРИМЕНИТЬ ПАРАМЕТРЫ"), imgui.ImVec2(210, 32)) then
        app.config.avoid_cameras = routeAvoid[0]
        app.config.camera_buffer = buffer[0]
        app.config.prefer_highways = highways[0]
        app.config.route_mode = routeSoft[0] and "soft" or "safe"
        app.saveConfig()
        if app.state.route then app.recalculateCurrentRoute() end
    end
    imgui.Spacing()
    imgui.TextColored(C.muted, u8(app.state.routeMessage or "Готов к расчёту"))
    if app.state.route then
        imgui.TextColored(C.green, u8("Маршрут: " .. shortDistance(app.state.routeRemaining or app.state.route.distance)))
        if app.state.routeEtaMinutes then imgui.TextColored(C.muted, u8(string.format("Расчётное время: %.0f мин", app.state.routeEtaMinutes))) end
        if imgui.Button(u8("ОЧИСТИТЬ МАРШРУТ"), imgui.ImVec2(180, 30)) then app.clearRoute() end
    end
end

local function drawStatistics(app)
    title("АНАЛИТИКА РЕЙСОВ", "Статистика сессии / накопительно")
    imgui.Spacing()
    local width = imgui.GetContentRegionAvail().x
    local half = (width - 12) / 2
    statCard("ДОСТАВКИ", tostring(app.state.deliveries or 0), "Подтверждённые сообщения сервера", half)
    imgui.SameLine()
    statCard("ВАЛОВЫЕ ВЫПЛАТЫ", money(app.state.income), "Распознано из чата", half)
    imgui.Spacing()
    statCard("РАСХОДЫ", money(app.state.expenses), "Распознано из уведомлений", half)
    imgui.SameLine()
    local net = (app.state.income or 0) - (app.state.expenses or 0)
    statCard("РАСЧЁТНЫЙ БАЛАНС", money(net), "Выплаты минус записанные расходы", half)
    imgui.Spacing()
    section("ПОСЛЕДНИЕ СОБЫТИЯ")
    imgui.TextWrapped(u8(tostring(app.state.lastEvent or "Пока нет записей")))
    imgui.TextColored(C.muted, u8("Статистика зависит от формулировок серверных сообщений и может быть неполной. Сверяй её с игровым балансом."))
end

local function drawSettings(app)
    title("ПЕРСОНАЛИЗАЦИЯ", "Настрой интерфейс под себя")
    section("ИГРОВОЙ HUD")
    local hud = imgui.new.bool(app.config.hud_enabled)
    if imgui.Checkbox(u8("Показывать компактный HUD"), hud) then app.config.hud_enabled = hud[0] end
    local distance = imgui.new.bool(app.config.hud_show_camera_distance)
    if imgui.Checkbox(u8("Показывать расстояние до зоны камеры"), distance) then app.config.hud_show_camera_distance = distance[0] end
    local autoRecalc = imgui.new.bool(app.config.auto_recalculate)
    if imgui.Checkbox(u8("Автоматически перестраивать путь при отклонении"), autoRecalc) then app.config.auto_recalculate = autoRecalc[0] end
    local speed = imgui.new.bool(app.config.hud_show_speed)
    if imgui.Checkbox(u8("Показывать скорость"), speed) then app.config.hud_show_speed = speed[0] end
    local vehicle = imgui.new.bool(app.config.hud_show_vehicle)
    if imgui.Checkbox(u8("Показывать транспорт"), vehicle) then app.config.hud_show_vehicle = vehicle[0] end
    local editHud = imgui.new.bool(app.config.hud_edit_mode)
    if imgui.Checkbox(u8("Режим размещения HUD: разрешить перетаскивание мышью"), editHud) then
        app.config.hud_edit_mode = editHud[0]
        hudPositionDirty = false
    end
    imgui.SetNextItemWidth(260)
    if imgui.SliderFloat(u8("Масштаб HUD"), scale, 0.70, 1.40, "%.2fx") then app.config.hud_scale = scale[0] end
    imgui.SetNextItemWidth(260)
    if imgui.SliderFloat(u8("Прозрачность HUD"), alpha, 0.35, 1.00, "%.2f") then app.config.hud_alpha = alpha[0] end
    imgui.SetNextItemWidth(260)
    if imgui.SliderFloat(u8("Позиция X"), hudX, 0, 1800, "%.0f") then app.config.hud_x = hudX[0] end
    imgui.SetNextItemWidth(260)
    if imgui.SliderFloat(u8("Позиция Y"), hudY, 0, 1000, "%.0f") then app.config.hud_y = hudY[0] end
    section("ОТОБРАЖЕНИЕ КАРТЫ")
    local drawRoute = imgui.new.bool(app.config.draw_route)
    if imgui.Checkbox(u8("Рисовать линию маршрута в мире"), drawRoute) then app.config.draw_route = drawRoute[0] end
    local drawCameras = imgui.new.bool(app.config.draw_camera_zones)
    if imgui.Checkbox(u8("Показывать известные сегменты камер (диагностика)"), drawCameras) then app.config.draw_camera_zones = drawCameras[0] end
    if imgui.Button(u8("СОХРАНИТЬ НАСТРОЙКИ"), imgui.ImVec2(220, 34)) then
        app.config.hud_show_camera_distance = distance[0]
        app.config.auto_recalculate = autoRecalc[0]
        app.config.hud_show_speed = speed[0]
        app.config.hud_show_vehicle = vehicle[0]
        app.saveConfig()
    end
    imgui.SameLine()
    if imgui.Button(u8("СБРОСИТЬ HUD"), imgui.ImVec2(150, 34)) then
        app.config.hud_x, app.config.hud_y = 28, 118
        app.config.hud_scale, app.config.hud_alpha = 1.0, 0.92
        hudX[0], hudY[0], scale[0], alpha[0] = 28, 118, 1.0, 0.92
        app.saveConfig()
    end
end

local pages = {
    overview = drawOverview,
    contracts = drawContracts,
    navigation = drawNavigation,
    statistics = drawStatistics,
    settings = drawSettings
}

local function drawMenu(app)
    stylePush()
    imgui.SetNextWindowSize(imgui.ImVec2(1040, 680), imgui.Cond.FirstUseEver)
    if app.config.menu_x and app.config.menu_x > 0 then
        imgui.SetNextWindowPos(imgui.ImVec2(app.config.menu_x, app.config.menu_y), imgui.Cond.FirstUseEver)
    end
    menuOpen[0] = app.state.menuOpen
    local visible = imgui.Begin("FURRY TRUCKER  //  DRIVER CONSOLE", menuOpen, imgui.WindowFlags.NoCollapse)
    app.state.menuOpen = menuOpen[0]
    if visible then
        imgui.BeginChild("##sidebar", imgui.ImVec2(190, 0), true)
        imgui.TextColored(C.cyan, u8("FURRY"))
        imgui.SameLine()
        imgui.TextColored(C.text, u8("TRUCKER"))
        imgui.TextColored(C.muted, u8("SAINT-LOUIS EDITION"))
        imgui.Separator()
        for _, item in ipairs(nav) do
            local selected = app.state.page == item.id
            if selected then imgui.PushStyleColor(imgui.Col.Button, C.cyanSoft) end
            if imgui.Button(u8(item.glyph .. "   " .. item.label), imgui.ImVec2(-1, 40)) then app.state.page = item.id end
            if selected then imgui.PopStyleColor() end
            imgui.Spacing()
        end
        imgui.SetCursorPosY(imgui.GetWindowHeight() - 84)
        imgui.Separator()
        imgui.TextColored(C.muted, u8("VERSION 1.0.0 BETA"))
        imgui.TextColored(C.muted, u8("FURRY STUDIO"))
        imgui.EndChild()
        imgui.SameLine()
        imgui.BeginChild("##main_content", imgui.ImVec2(0, 0), false)
        local draw = pages[app.state.page] or drawOverview
        draw(app)
        imgui.EndChild()
    end
    imgui.End()
    stylePop()
end

local function drawHud(app)
    if not app.config.hud_enabled then return end
    local x, y = app.config.hud_x or 28, app.config.hud_y or 118
    local s = app.config.hud_scale or 1.0
    local a = app.config.hud_alpha or 0.92
    imgui.SetNextWindowPos(imgui.ImVec2(x, y), imgui.Cond.Always)
    imgui.SetNextWindowBgAlpha(a)
    imgui.SetNextWindowSize(imgui.ImVec2(285 * s, 122 * s), imgui.Cond.Always)
    local editMode = app.config.hud_edit_mode == true
    local flags = imgui.WindowFlags.NoResize + imgui.WindowFlags.NoScrollbar + imgui.WindowFlags.NoSavedSettings
    if not editMode then
        flags = flags + imgui.WindowFlags.NoTitleBar + imgui.WindowFlags.NoMove + imgui.WindowFlags.NoInputs
    end
    imgui.Begin(editMode and "FURRY TRUCKER  //  ПЕРЕМЕЩЕНИЕ HUD" or "##furrytrucker_passive_hud", nil, flags)
    imgui.TextColored(C.cyan, u8("FURRY TRUCKER"))
    if app.config.hud_show_vehicle then
        imgui.SameLine()
        imgui.TextColored(C.text, u8("  " .. tostring(app.state.vehicleName or "—")))
    end
    if app.config.hud_show_speed then
        imgui.TextColored(C.text, u8("SPEED  " .. tostring(app.state.vehicleSpeed or 0) .. " km/h"))
        imgui.SameLine()
    end
    if app.state.route then
        imgui.TextColored(C.green, u8("ROUTE  " .. shortDistance(app.state.routeRemaining or app.state.route.distance)))
    else
        imgui.TextColored(C.muted, u8("ROUTE  не задан"))
    end
    if app.config.hud_show_camera_distance then
        local d = app.state.cameraDistance
        local color = d and d < (app.config.camera_buffer + 25) and C.orange or C.muted
        imgui.TextColored(color, u8("CAMERA  " .. (d and shortDistance(d) or "—")))
    end
    if editMode then
        local pos = imgui.GetWindowPos()
        if not lastHudPosition or math.abs(pos.x - lastHudPosition.x) > 0.5 or math.abs(pos.y - lastHudPosition.y) > 0.5 then
            if lastHudPosition then hudPositionDirty = true end
            app.config.hud_x, app.config.hud_y = pos.x, pos.y
            hudX[0], hudY[0] = pos.x, pos.y
            lastHudPosition = { x = pos.x, y = pos.y }
        end
        if hudPositionDirty and not imgui.IsMouseDown(0) then
            app.saveConfig()
            hudPositionDirty = false
        end
    else
        lastHudPosition = nil
        hudPositionDirty = false
    end
    imgui.End()
end

function UI.register(app)
    appRef = app
    menuOpen[0] = app.state.menuOpen

    imgui.OnFrame(
        function() return appRef ~= nil end,
        function(player)
            if not appRef then return end
            if appRef.state.menuOpen then
                player.HideCursor = false
                drawMenu(appRef)
            elseif appRef.config.hud_enabled then
                player.HideCursor = appRef.config.hud_edit_mode ~= true
                stylePush()
                drawHud(appRef)
                stylePop()
            else
                player.HideCursor = true
            end
        end
    )
end

function UI.syncSettings(config)
    if not config then return end
    routeAvoid[0] = config.avoid_cameras == true
    routeSoft[0] = config.route_mode == "soft"
    highways[0] = config.prefer_highways ~= false
    buffer[0] = config.camera_buffer or 22
    scale[0] = config.hud_scale or 1.0
    alpha[0] = config.hud_alpha or 0.92
    hudX[0] = config.hud_x or 28
    hudY[0] = config.hud_y or 118
end

return UI
