local ContractParser = {}

local upper = {
    "А", "Б", "В", "Г", "Д", "Е", "Ё", "Ж", "З", "И", "Й", "К", "Л", "М", "Н", "О",
    "П", "Р", "С", "Т", "У", "Ф", "Х", "Ц", "Ч", "Ш", "Щ", "Ъ", "Ы", "Ь", "Э", "Ю", "Я"
}
local lower = {
    "а", "б", "в", "г", "д", "е", "ё", "ж", "з", "и", "й", "к", "л", "м", "н", "о",
    "п", "р", "с", "т", "у", "ф", "х", "ц", "ч", "ш", "щ", "ъ", "ы", "ь", "э", "ю", "я"
}

local function normalize(value)
    value = tostring(value or ""):lower()
    for index, character in ipairs(upper) do
        value = value:gsub(character, lower[index])
    end
    return value
end

local function stripColors(value)
    return (tostring(value or ""):gsub("{%x+}", ""))
end

local function trim(value)
    return (tostring(value or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function resolveDestination(destinationText, terminals)
    local value = normalize(destinationText)
    local best
    for _, terminal in ipairs(terminals or {}) do
        if terminal.kind == "delivery" or terminal.kind == "both" then
            for _, alias in ipairs(terminal.aliases or {}) do
                local candidate = normalize(alias)
                if value:find(candidate, 1, true) and (not best or #candidate > best.length) then
                    best = { terminal = terminal, length = #candidate }
                end
            end
        end
    end
    return best and best.terminal or nil
end

function ContractParser.parse(dialogText, terminals)
    local result = {}
    for line in tostring(dialogText or ""):gmatch("[^\r\n]+") do
        local clean = trim(stripColors(line))
        -- Current contract-board presentation: 12. Source -> Destination [230 / 600].
        local id, source, destination, tonsCurrent, tonsTotal = clean:match(
            "(%d+)%.%s*(.-)%s*%-%>%s*(.-)%s*%[(%d+)%s*/%s*(%d+)%]"
        )
        if id and source and destination then
            local terminal = resolveDestination(destination, terminals)
            result[#result + 1] = {
                id = tonumber(id),
                source = trim(source),
                destinationText = trim(destination),
                destination = terminal,
                cargo = "Не указано в строке списка",
                tonsCurrent = tonumber(tonsCurrent),
                tonsTotal = tonumber(tonsTotal),
                company = "Не указана в строке списка",
                raw = clean
            }
        end
    end
    return result
end

return ContractParser
