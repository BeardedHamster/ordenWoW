local ADDON_NAME = ...
local eventFrame = CreateFrame("Frame")

OrdenDB = OrdenDB or {}

local DEFAULT_CONFIG = {
    enabled = true,
}

-- Фразовые замены выполняются первыми, чтобы не конфликтовать с заменой отдельных слов.
local PHRASE_REPLACEMENTS = {
    ["ГИЛЬДЕЙСКИЙ БАНК"] = "БАНК ОРДЕНА",
    ["Гильдейский банк"] = "Банк ордена",
    ["гильдейский банк"] = "банк ордена",
}

-- Склонения слова "гильдия" -> "орден".
local WORD_REPLACEMENTS = {
    -- ВЕРХНИЙ РЕГИСТР
    ["ГИЛЬДИИ"] = "ОРДЕНА",
    ["ГИЛЬДИЮ"] = "ОРДЕН",
    ["ГИЛЬДИЕЙ"] = "ОРДЕНОМ",
    ["ГИЛЬДИЯМ"] = "ОРДЕНАМ",
    ["ГИЛЬДИЯХ"] = "ОРДЕНАХ",
    ["ГИЛЬДИЯ"] = "ОРДЕН",

    -- С заглавной буквы
    ["Гильдии"] = "Ордена",
    ["Гильдию"] = "Орден",
    ["Гильдией"] = "Орденом",
    ["Гильдиям"] = "Орденам",
    ["Гильдиях"] = "Орденах",
    ["Гильдия"] = "Орден",

    -- Строчные формы
    ["гильдии"] = "ордена",
    ["гильдию"] = "орден",
    ["гильдией"] = "орденом",
    ["гильдиям"] = "орденам",
    ["гильдиях"] = "орденах",
    ["гильдия"] = "орден",
}

-- Глобальные строки интерфейса, которые безопасно править напрямую.
local GLOBAL_STRING_KEYS = {
    "GUILD",
    "GUILD_CONTROL",
    "GUILD_INFORMATION",
    "GUILD_ROSTER",
    "GUILD_MOTD_LABEL",
    "GUILD_NEW_TITLE",
    "GUILD_BANK",
    "GUILD_RANK0_DESC",
    "GUILD_RANK1_DESC",
    "GUILD_RANK2_DESC",
    "GUILD_RANK3_DESC",
    "GUILD_RANK4_DESC",
}

-- Защита от рекурсии при программном обновлении FontString внутри хуков.
local activeHookUpdates = setmetatable({}, { __mode = "k" })

local function ReplaceWholeWord(text, target, replacement)
    -- Границы кириллического слова через Lua frontier pattern (%f[...]).
    local pattern = "%f[%а-яА-ЯёЁ]" .. target .. "%f[^%а-яА-ЯёЁ]"
    return text:gsub(pattern, replacement)
end

local function ReplaceGuildText(text)
    if type(text) ~= "string" or text == "" then
        return text
    end

    local result = text

    for oldPhrase, newPhrase in pairs(PHRASE_REPLACEMENTS) do
        result = ReplaceWholeWord(result, oldPhrase, newPhrase)
    end

    for oldWord, newWord in pairs(WORD_REPLACEMENTS) do
        result = ReplaceWholeWord(result, oldWord, newWord)
    end

    return result
end

local function UpdateFontStringText(fontString)
    if not OrdenDB.enabled or activeHookUpdates[fontString] then
        return
    end
    if not fontString or fontString:IsForbidden() or fontString:IsProtected() then
        return
    end
    if not fontString.GetObjectType or fontString:GetObjectType() ~= "FontString" then
        return
    end

    local currentText = fontString:GetText()
    local updatedText = ReplaceGuildText(currentText)
    if updatedText and updatedText ~= currentText then
        activeHookUpdates[fontString] = true
        fontString:SetText(updatedText)
        activeHookUpdates[fontString] = nil
    end
end

local function ApplyGlobalStrings()
    if not OrdenDB.enabled then
        return
    end

    for _, key in ipairs(GLOBAL_STRING_KEYS) do
        local currentValue = _G[key]
        if type(currentValue) == "string" then
            _G[key] = ReplaceGuildText(currentValue)
        end
    end
end

local function ScanFrameFontStrings(frame)
    if not OrdenDB.enabled or not frame or frame:IsForbidden() then
        return
    end

    for _, region in ipairs({ frame:GetRegions() }) do
        UpdateFontStringText(region)
    end

    for _, child in ipairs({ frame:GetChildren() }) do
        ScanFrameFontStrings(child)
    end
end

local function ScanTooltip(tooltip)
    if not OrdenDB.enabled or not tooltip or tooltip:IsForbidden() then
        return
    end

    -- Обновляем стандартные строки GameTooltipTextLeftN / GameTooltipTextRightN и любые дочерние FontString.
    ScanFrameFontStrings(tooltip)
end

local function RefreshUI()
    if not OrdenDB.enabled then
        return
    end

    ApplyGlobalStrings()
    ScanFrameFontStrings(UIParent)
    ScanTooltip(GameTooltip)
end

local function HookFontStringSetText()
    local probe = UIParent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    local fsMeta = getmetatable(probe)
    probe:Hide()

    if not (fsMeta and fsMeta.__index and fsMeta.__index.SetText) then
        return
    end

    hooksecurefunc(fsMeta.__index, "SetText", function(self, text)
        if not OrdenDB.enabled or activeHookUpdates[self] then
            return
        end
        if not self or self:IsForbidden() or self:IsProtected() or type(text) ~= "string" then
            return
        end

        local updatedText = ReplaceGuildText(text)
        if updatedText ~= text then
            activeHookUpdates[self] = true
            self:SetText(updatedText)
            activeHookUpdates[self] = nil
        end
    end)
end

local function HookTooltips()
    if not GameTooltip then
        return
    end

    -- При каждом показе подсказки при наведении курсора обновляем все её текстовые строки.
    GameTooltip:HookScript("OnShow", function(self)
        ScanTooltip(self)
    end)

    -- Дополнительные методы наполнения тултипа (например, при наведении на игроков, предметы или ссылки).
    local tooltipMethods = {
        "SetUnit",
        "SetBagItem",
        "SetInventoryItem",
        "SetHyperlink",
        "SetAction",
        "SetSpellByID",
    }

    for _, methodName in ipairs(tooltipMethods) do
        if type(GameTooltip[methodName]) == "function" then
            hooksecurefunc(GameTooltip, methodName, function(self)
                ScanTooltip(self)
            end)
        end
    end
end

local function SendOrdenChatMessage(message)
    if not message or message:match("^%s*$") then
        print("|cff33ff99[Орден]|r Использование: |cffffd100/орден <сообщение>|r, |cffffd100/орден toggle|r или |cffffd100/орден refresh|r")
        return
    end

    if not IsInGuild() then
        print("|cffff5555[Орден]|r Вы не состоите в ордене (гильдии).")
        return
    end

    SendChatMessage(message, "GUILD")
end

-- Команды чата: /орден и /orden
SLASH_ORDEN_RU1 = "/орден"
SLASH_ORDEN_EN1 = "/orden"

local function HandleSlashCommand(msg)
    local trimmed = (msg or ""):match("^%s*(.-)%s*$")
    local command = trimmed:lower()

    if command == "" or command == "help" then
        print("|cff33ff99[Орден]|r Команды:")
        print("  |cffffd100/орден <текст>|r — отправить сообщение в чат ордена")
        print("  |cffffd100/орден toggle|r — включить или выключить замену текста")
        print("  |cffffd100/орден refresh|r — обновить видимые надписи интерфейса")
        return
    end

    if command == "toggle" then
        OrdenDB.enabled = not OrdenDB.enabled
        local stateLabel = OrdenDB.enabled and "|cff00ff00включена|r" or "|cffff5555выключена|r"
        print("|cff33ff99[Орден]|r Замена текста: " .. stateLabel)
        if OrdenDB.enabled then
            RefreshUI()
        end
        return
    end

    if command == "refresh" then
        RefreshUI()
        print("|cff33ff99[Орден]|r Надписи обновлены.")
        return
    end

    SendOrdenChatMessage(trimmed)
end

SlashCmdList["ORDEN_RU"] = HandleSlashCommand
SlashCmdList["ORDEN_EN"] = HandleSlashCommand

eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")

eventFrame:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        for key, defaultValue in pairs(DEFAULT_CONFIG) do
            if OrdenDB[key] == nil then
                OrdenDB[key] = defaultValue
            end
        end
        ApplyGlobalStrings()
        HookFontStringSetText()
        HookTooltips()
    elseif event == "PLAYER_ENTERING_WORLD" then
        RefreshUI()
    end
end)