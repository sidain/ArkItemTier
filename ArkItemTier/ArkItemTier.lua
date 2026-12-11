-- ArkItemTier: Main entry point

local addonName = ...

local function ApplyDefaults(target, defaults)
    for k, v in pairs(defaults) do
        if target[k] == nil then
            target[k] = v
        end
    end
end

local function Init()
    if type(ArkItemTierDB) ~= "table" then ArkItemTierDB = {} end
    ApplyDefaults(ArkItemTierDB, ArkItemTier.Constants.DefaultConfig)
    ArkItemTier.DB = ArkItemTierDB

    ArkItemTier.ArkInv.Setup()
    ArkItemTier.Config.BuildSettingsPanel()
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(self, _, loadedAddon)
    if loadedAddon ~= addonName then return end
    Init()
    self:UnregisterEvent("ADDON_LOADED")
end)

-- ---------------------------------------------------------------------------
-- Slash commands
-- ---------------------------------------------------------------------------

local function Print(msg)
    print("|cff00ff00[ArkItemTier]|r " .. msg)
end

local VALID_MODES = { short = true, abbrev = true, full = true, number = true }
local VALID_ANCHORS = {
    TOPLEFT = true, TOPRIGHT = true, BOTTOMLEFT = true, BOTTOMRIGHT = true,
}

local function PrintStatus()
    local db = ArkItemTier.DB
    Print("enabled: " .. tostring(db.enabled))
    Print("displayMode: " .. db.displayMode)
    Print("useColors: " .. tostring(db.useColors))
    Print("anchor: " .. db.anchor)
    Print("debug: " .. tostring(db.debug))
end

local function PrintHelp()
    Print("/arkitemtier                (opens the options panel)")
    Print("/arkitemtier enable|disable")
    Print("/arkitemtier mode short|abbrev|full|number")
    Print("/arkitemtier colors on|off")
    Print("/arkitemtier anchor TOPLEFT|TOPRIGHT|BOTTOMLEFT|BOTTOMRIGHT")
    Print("/arkitemtier offset <x> <y>")
    Print("/arkitemtier debug on|off")
    Print("/arkitemtier refresh")
    Print("/arkitemtier status")
end

SLASH_ARKITEMTIER1 = "/arkitemtier"
SLASH_ARKITEMTIER2 = "/ait"
SlashCmdList["ARKITEMTIER"] = function(msg)
    local db = ArkItemTier.DB
    if not db then return end

    local cmd, arg = msg:match("^(%S*)%s*(.-)$")
    cmd = (cmd or ""):lower()
    arg = (arg or ""):lower()

    if cmd == "" then
        if ArkItemTier.Config.CategoryID then
            Settings.OpenToCategory(ArkItemTier.Config.CategoryID)
        else
            PrintHelp()
        end
    elseif cmd == "enable" then
        db.enabled = true
        ArkItemTier.ArkInv.RefreshAll()
        Print("enabled")
    elseif cmd == "disable" then
        db.enabled = false
        ArkItemTier.ArkInv.RefreshAll()
        Print("disabled")
    elseif cmd == "mode" then
        if VALID_MODES[arg] then
            db.displayMode = arg
            ArkItemTier.Cache.Clear()
            ArkItemTier.ArkInv.RefreshAll()
            Print("display mode set to " .. arg)
        else
            Print("usage: /arkitemtier mode short|abbrev|full|number")
        end
    elseif cmd == "colors" then
        if arg == "on" then
            db.useColors = true
            ArkItemTier.ArkInv.RefreshAll()
            Print("colors on")
        elseif arg == "off" then
            db.useColors = false
            ArkItemTier.ArkInv.RefreshAll()
            Print("colors off")
        else
            Print("usage: /arkitemtier colors on|off")
        end
    elseif cmd == "anchor" then
        local upper = arg:upper()
        if VALID_ANCHORS[upper] then
            db.anchor = upper
            ArkItemTier.ArkInv.RefreshAll()
            Print("anchor set to " .. upper)
        else
            Print("usage: /arkitemtier anchor TOPLEFT|TOPRIGHT|BOTTOMLEFT|BOTTOMRIGHT")
        end
    elseif cmd == "offset" then
        local x, y = arg:match("^(%-?%d+)%s+(%-?%d+)$")
        x, y = tonumber(x), tonumber(y)
        if x and y then
            db.offsetX = x
            db.offsetY = y
            ArkItemTier.ArkInv.RefreshAll()
            Print(("offset set to %d, %d"):format(x, y))
        else
            Print("usage: /arkitemtier offset <x> <y>")
        end
    elseif cmd == "debug" then
        if arg == "on" then
            db.debug = true
            Print("debug on")
        elseif arg == "off" then
            db.debug = false
            Print("debug off")
        else
            Print("usage: /arkitemtier debug on|off")
        end
    elseif cmd == "refresh" then
        ArkItemTier.Cache.Clear()
        ArkItemTier.ArkInv.RefreshAll()
        Print("refreshed")
    elseif cmd == "status" then
        PrintStatus()
    else
        PrintHelp()
    end
end
