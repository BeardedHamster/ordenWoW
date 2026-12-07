local ADDON_NAME = ...
local ordenFrame = CreateFrame("Frame")

OrdenDB = OrdenDB or {}

local DEFAULT_CONFIG = {
    enabled = true,
    replaceChat = false,
}

-- Map common Russian forms of "гильдия" to matching forms of "орден".
local WORD_REPLACEMENTS = {
    ["ГИЛЬДИИ"] = "ОРДЕНА",
    ["ГИЛЬДИЮ"] = "ОРДЕН",
    ["ГИЛЬДИЕЙ"] = "ОРДЕНОМ",
    ["ГИЛЬДИЯМ"] = "ОРДЕНАМ",
    ["ГИЛЬДИЯХ"] = "ОРДЕНАХ",
    ["ГИЛЬДИЯ"] = "ОРДЕН",

    ["Гильдии"] = "Ордена",
    ["Гильдию"] = "Орден",
    ["Гильдией"] = "Орденом",
    ["Гильдиям"] = "Орденам",
    ["Гильдиях"] = "Орденах",
    ["Гильдия"] = "Орден",

    ["гильдии"] = "ордена",
    ["гильдию"] = "орден",
    ["гильдией"] = "орденом",
    ["гильдиям"] = "орденам",
    ["гильдиях"] = "орденах",
    ["гильдия"] = "орден",
}

-- Safe global string keys commonly shown in UI labels.
local SAFE_GLOBAL_STRINGS = {
    "GUILD",
    "GUILD_CONTROL",
    "GUILD_INFORMATION",
    "GUILD_ROSTER",
    "GUILD_MOTD_LABEL",
    "GUILD_NEW_TITLE",
    "GUILD_RANK0_DESC",
    "GUILD_RANK1_DESC",
    "GUILD_RANK2_DESC",
    "GUILD_RANK3_DESC",
    "GUILD_RANK4_DESC",
}

local function ReplaceGuildWords(text)
    if type(text) ~= "string" or text == "" then
        return text
    end

    local result = text
    for oldWord, newWord in pairs(WORD_REPLACEMENTS) do
        -- Match whole Cyrillic words using Lua frontier patterns.
        local pattern = "%f[%а-яА-ЯёЁ]" .. oldWord .. "%f[^%а-яА-ЯёЁ]"
        result = result:gsub(pattern, newWord)
    end
    return result
end

local function ApplyGlobalStringReplacements()
    if not OrdenDB.enabled then
        return
    end

    for _, key in ipairs(SAFE_GLOBAL_STRINGS) do
        local val = _G[key]
        if type(val) == "string" then
            _G[key] = ReplaceGuildWords(val)
        end
    end
end

local function ScanFontStrings(rootFrame)
    if not OrdenDB.enabled or not rootFrame then
        return
    end

    local regions = { rootFrame:GetRegions() }
    for _, region in ipairs(regions) do
        if region and region.GetObjectType and region:GetObjectType() == "FontString" then
            if not region:IsProtected() then
                local currentText = region:GetText()
                local updatedText = ReplaceGuildWords(currentText)
                if updatedText and updatedText ~= currentText then
                    region:SetText(updatedText)
                end
            end
        end
    end

    local children = { rootFrame:GetChildren() }
    for _, child in ipairs(children) do
        if child and not child:IsForbidden() then
            ScanFontStrings(child)
        end
    end
end

local function SendToOrdenChat(message)
    if not message or message:match("^%s*$") then
        print("|cff33ff99[Орден]|r Использование: |cffffd100/орден <сообщение>|r или |cffffd100/орден toggle|r")
        return
    end

    if not IsInGuild() then
        print("|cffff5555[Орден]|r Вы не состоите в ордене (гильдии).")
        return
    end

    SendChatMessage(message, "GUILD")
end

-- Slash commands: /орден and /orden
SLASH_ORDEN_RU1 = "/орден"
SLASH_ORDEN_EN1 = "/orden"

local function HandleOrdenSlash(msg)
    local trimmed = msg and msg:match("^%s*(.-)%s*$") or ""
    local lower = trimmed:lower()

    if lower == "" or lower == "help" then
        print("|cff33ff99[Орден v0.2.0]|r Команды:")
        print("  |cffffd100/орден <текст>|r — отправить сообщение в чат ордена")
        print("  |cffffd100/орден toggle|r — включить или выключить замену текста")
        print("  |cffffd100/орден refresh|r — принудительно обновить видимые надписи")
        return
    elseif lower == "toggle" then
        OrdenDB.enabled = not OrdenDB.enabled
        print("|cff33ff99[Орден]|r Замена текста: " .. (OrdenDB.enabled and "|cff00ff00включена|r" or "|cffff5555выключена|r"))
        if OrdenDB.enabled then
            ApplyGlobalStringReplacements()
            ScanFontStrings(UIParent)
        end
        return
    elseif lower == "refresh" then
        ApplyGlobalStringReplacements()
        ScanFontStrings(UIParent)
        print("|cff33ff99[Орден]|r Надписи обновлены.")
        return
    end

    SendToOrdenChat(trimmed)
end

SlashCmdList["ORDEN_RU"] = HandleOrdenSlash
SlashCmdList["ORDEN_EN"] = HandleOrdenSlash

-- Hook FontString:SetText so newly updated UI labels also get replaced.
local function HookFontStrings()
    local probe = UIParent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    local fsMeta = getmetatable(probe)
    probe:Hide()

    if fsMeta and fsMeta.__index and fsMeta.__index.SetText then
        hooksecurefunc(fsMeta.__index, "SetText", function(self, text)
            if not OrdenDB.enabled or not self or self:IsProtected() then
                return
            end
            if type(text) == "string" then
                local replaced = ReplaceGuildWords(text)
                if replaced ~= text then
                    -- Avoid recursion by only calling when text differs.
                    rawset(self, "_ordenUpdating", true)
                    getmetatable(self).__index.SetText(self, replaced)
                    rawset(self, "_ordenUpdating", nil)
                end
            end
        end)
    end
end

ordenFrame:RegisterEvent("ADDON_LOADED")
ordenFrame:RegisterEvent("PLAYER_ENTERING_WORLD")

ordenFrame:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        for k, v in pairs(DEFAULT_CONFIG) do
            if OrdenDB[k] == nil then
                OrdenDB[k] = v
            end
        end
        ApplyGlobalStringReplacements()
        HookFontStrings()
    elseif event == "PLAYER_ENTERING_WORLD" then
        ApplyGlobalStringReplacements()
        ScanFontStrings(UIParent)
    end
end)