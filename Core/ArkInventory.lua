-- ArkItemTier: ArkInventory integration
--
-- ArkInventory replaces Blizzard's container frames entirely, so this hooks
-- ArkInventory's own public API instead of the default ContainerFrame system:
--   ArkInventory.API.ItemFrameLoaded    - fires once per item-button frame
--                                          the first time it's created
--   ArkInventory.API.ItemFrameUpdated   - fires whenever a button's contents
--                                          change (item swapped, bag opened, etc)
--   ArkInventory.API.ItemFrameLoadedIterate() - iterates every currently
--                                          loaded item-button frame
--   ArkInventory.API.ItemFrameItemTableGet(frame) - returns the item data
--                                          table (used for bank/vault/offline
--                                          frames that don't carry bag/slot)
--   frame.ARK_Data.blizzard_id / .slot_id - the bag/slot for on-hand bag &
--                                          bank frames

ArkItemTier = ArkItemTier or {}
ArkItemTier.ArkInv = {}

local hooksInstalled = false

local function IsAddonEnabled()
    local db = ArkItemTier.DB
    return db and db.enabled
end

local function GetFontScale()
    local db = ArkItemTier.DB
    return (db and db.fontSize) or 1
end

local function GetAnchorSettings()
    local db = ArkItemTier.DB or ArkItemTier.Constants.DefaultConfig
    local anchor = db.anchor or "TOPRIGHT"
    local offsetX = db.offsetX or -2
    local offsetY = db.offsetY or -2
    return anchor, offsetX, offsetY
end

-- ---------------------------------------------------------------------------
-- Badge creation / positioning
-- ---------------------------------------------------------------------------

local function EnsureBadge(frame)
    if not frame or frame.ArkItemTierText then return end

    local text = frame:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    text:SetJustifyH("RIGHT")

    -- Subtle white glow so the badge stays readable regardless of icon
    -- brightness or badge color.
    text:SetShadowColor(1, 1, 1, 0.85)
    text:SetShadowOffset(1, -1)

    frame.ArkItemTierText = text
end

local function ApplyBadgePosition(frame)
    local text = frame.ArkItemTierText
    if not text then return end

    local anchor, offsetX, offsetY = GetAnchorSettings()
    text:ClearAllPoints()
    text:SetPoint(anchor, frame, anchor, offsetX, offsetY)
    text:SetScale(GetFontScale())
end

local function HideBadge(frame)
    if frame and frame.ArkItemTierText then
        frame.ArkItemTierText:SetText("")
        frame.ArkItemTierText:Hide()
    end
end

-- ---------------------------------------------------------------------------
-- Resolving an item behind an ArkInventory item-button frame
-- ---------------------------------------------------------------------------

local function BuildDetailsFromBagSlot(bag, slot)
    if type(bag) ~= "number" or type(slot) ~= "number" then return nil end
    if not C_Container or not C_Container.GetContainerItemLink then return nil end

    local itemLink = C_Container.GetContainerItemLink(bag, slot)
    if not itemLink then return nil end

    local details = { itemLink = itemLink }

    if ItemLocation and ItemLocation.CreateFromBagAndSlot then
        details.itemLocation = ItemLocation:CreateFromBagAndSlot(bag, slot)
    end

    if C_TooltipInfo and C_TooltipInfo.GetBagItem then
        details.tooltipGetter = function()
            return C_TooltipInfo.GetBagItem(bag, slot)
        end
    end

    return details
end

local function BuildDetailsFromItemLink(itemLink)
    if not itemLink then return nil end

    local details = { itemLink = itemLink }

    if C_TooltipInfo and C_TooltipInfo.GetHyperlink then
        details.tooltipGetter = function()
            return C_TooltipInfo.GetHyperlink(itemLink)
        end
    end

    return details
end

-- Covers bank / guild vault / offline-character frames, which don't carry a
-- live bag+slot but expose the item link through ArkInventory's own API.
local function BuildDetailsFromArkItemTable(frame)
    local ArkInventory = _G.ArkInventory
    if not ArkInventory or not ArkInventory.API then return nil end
    if not ArkInventory.API.ItemFrameItemTableGet then return nil end

    local ok, itemTable = pcall(ArkInventory.API.ItemFrameItemTableGet, frame)
    if not ok or not itemTable or not itemTable.h then return nil end

    return BuildDetailsFromItemLink(itemTable.h)
end

local function ResolveDetailsForFrame(frame)
    local arkData = frame and frame.ARK_Data
    if arkData then
        local details = BuildDetailsFromBagSlot(arkData.blizzard_id, arkData.slot_id)
        if details then return details end
    end

    return BuildDetailsFromArkItemTable(frame)
end

-- ---------------------------------------------------------------------------
-- Update
-- ---------------------------------------------------------------------------

local function UpdateFrame(frame)
    if not frame then return end

    EnsureBadge(frame)
    ApplyBadgePosition(frame)

    if not IsAddonEnabled() then
        HideBadge(frame)
        return
    end

    local details = ResolveDetailsForFrame(frame)
    if not details then
        HideBadge(frame)
        return
    end

    local track, maxed = ArkItemTier.Scanner.Resolve(details)
    if not track then
        HideBadge(frame)
        return
    end

    local display = ArkItemTier.Scanner.GetDisplayData(track, maxed)
    if not display then
        HideBadge(frame)
        return
    end

    frame.ArkItemTierText:SetText(display.text)
    frame.ArkItemTierText:SetTextColor(display.r, display.g, display.b)
    frame.ArkItemTierText:Show()
end

-- Processes a batch of frames per tick instead of looping through everything
-- synchronously in one call, so a big first pass (login, reload, or a fresh
-- ArkInventory hook install) doesn't stall the client in one long hitch.
local BATCH_SIZE = 15

local function QueueBatchedUpdate(frames)
    local index = 0

    local function ProcessBatch()
        local processed = 0
        while index < #frames and processed < BATCH_SIZE do
            index = index + 1
            processed = processed + 1
            UpdateFrame(frames[index])
        end
        if index < #frames then
            C_Timer.After(0, ProcessBatch)
        end
    end

    ProcessBatch()
end

function ArkItemTier.ArkInv.RefreshAll()
    local ArkInventory = _G.ArkInventory
    if not ArkInventory or not ArkInventory.API then return end
    if not ArkInventory.API.ItemFrameLoadedIterate then return end

    -- Draining the iterator into a plain array is cheap (no tooltip/API
    -- calls happen here); the expensive per-item work is deferred below so
    -- it can be spread across several frames instead of one long stall.
    local frames = {}
    for _, frame in ArkInventory.API.ItemFrameLoadedIterate() do
        frames[#frames + 1] = frame
    end

    QueueBatchedUpdate(frames)
end

-- ---------------------------------------------------------------------------
-- Hooking ArkInventory's frame lifecycle
-- ---------------------------------------------------------------------------

local function InstallHooks()
    if hooksInstalled then return end

    local ArkInventory = _G.ArkInventory
    if not ArkInventory or not ArkInventory.API then return end
    if not ArkInventory.API.ItemFrameLoaded or not ArkInventory.API.ItemFrameUpdated then return end

    hooksecurefunc(ArkInventory.API, "ItemFrameLoaded", function(frame)
        UpdateFrame(frame)
    end)

    hooksecurefunc(ArkInventory.API, "ItemFrameUpdated", function(frame)
        UpdateFrame(frame)
    end)

    hooksInstalled = true

    -- Cover any frames ArkInventory already created before we got here.
    ArkItemTier.ArkInv.RefreshAll()
end

local function CheckAndLoadArkInventory()
    if not C_AddOns or not C_AddOns.GetAddOnInfo then return end

    local _, _, _, loadable = C_AddOns.GetAddOnInfo("ArkInventory")
    if not loadable then return end

    local _, loaded = C_AddOns.IsAddOnLoaded("ArkInventory")
    if loaded then
        InstallHooks()
        return
    end

    local loader = CreateFrame("Frame")
    loader:RegisterEvent("ADDON_LOADED")
    loader:SetScript("OnEvent", function(self, _, addonName)
        if addonName ~= "ArkInventory" then return end
        self:UnregisterEvent("ADDON_LOADED")
        InstallHooks()
    end)
end

function ArkItemTier.ArkInv.Setup()
    CheckAndLoadArkInventory()
end
