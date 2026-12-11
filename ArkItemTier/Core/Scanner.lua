-- ArkItemTier: Item analysis - resolves upgrade track (Explorer -> Myth, PvP tracks)
--
-- `details` passed into Resolve() is a plain table:
--   details.itemLink      (required) - item hyperlink string
--   details.itemLocation  (optional) - ItemLocation, enables the most accurate
--                                      C_ItemUpgrade lookup
--   details.tooltipGetter (optional) - function() -> tooltipInfo, used as a
--                                      fallback when the upgrade API can't be used

ArkItemTier = ArkItemTier or {}
ArkItemTier.Scanner = {}

local BonusIDToTrack = ArkItemTier.Constants.BonusIDToTrack
local TrackNames = ArkItemTier.Constants.TrackNames

local function MatchKnownTrack(name)
    if not name or name == "" then return nil end
    for _, knownTrack in ipairs(TrackNames) do
        if name:find(knownTrack, 1, true) then
            return knownTrack
        end
    end
    return nil
end

local function FirstPresentValue(source, keys)
    for _, key in ipairs(keys) do
        local value = source[key]
        if value and value ~= "" then
            return value
        end
    end
    return nil
end

local function GetBonusIDs(itemLink)
    if not itemLink then return nil end
    local plain = itemLink:match("item:[0-9:%-]+")
    if not plain then return nil end

    local parts = { strsplit(":", plain) }
    local numBonus = tonumber(parts[14])
    if not numBonus or numBonus == 0 then return nil end

    local ids = {}
    for i = 1, numBonus do
        local id = tonumber(parts[14 + i])
        if id then ids[#ids + 1] = id end
    end
    return ids
end

local function HasUpgradeAPI()
    return C_ItemUpgrade ~= nil and C_ItemUpgrade.GetItemUpgradeInfo ~= nil
end

local function IsItemAtLocation(itemLocation)
    if not C_Item or not C_Item.DoesItemExist then return false end
    return C_Item.DoesItemExist(itemLocation)
end

local function GetTrackFromUpgradeEntries(entries)
    if type(entries) ~= "table" then return nil end
    for _, entry in ipairs(entries) do
        local name = FirstPresentValue(entry, { "bandTitle", "trackDescription", "trackName" })
        local track = MatchKnownTrack(name)
        if track then return track end
    end
    return nil
end

local function DetectViaUpgradeAPI(itemLocation)
    if not itemLocation then return nil end
    if not HasUpgradeAPI() then return nil end
    if not IsItemAtLocation(itemLocation) then return nil end

    local ok, info = pcall(C_ItemUpgrade.GetItemUpgradeInfo, itemLocation)
    if not ok or not info then return nil end

    local entryTrack = GetTrackFromUpgradeEntries(info.upgradeInfo)
    if entryTrack then return entryTrack end

    local topName = FirstPresentValue(info, { "bandTitle", "trackName" })
    return MatchKnownTrack(topName)
end

local function DetectViaBonusIDs(itemLink)
    local ids = GetBonusIDs(itemLink)
    if not ids then return nil end
    for _, id in ipairs(ids) do
        local track = BonusIDToTrack[id]
        if track then return track end
    end
    return nil
end

-- Bonus IDs are reused across expansions for unrelated purposes (sockets,
-- tertiary stats, warforged, etc.), so a number that means "Myth track" this
-- season can just as easily mean something else entirely on an old item.
-- Only trust the bonus-ID fallback for items that actually belong to the
-- current expansion, to avoid false badges on legacy/transmog gear.
local function IsCurrentExpansionItem(itemLink)
    if not (C_Item and C_Item.GetItemInfo) then return nil end
    local ok, expansionID = pcall(function()
        return select(15, C_Item.GetItemInfo(itemLink))
    end)
    if not ok or expansionID == nil then return nil end -- not yet cached; unknown
    if LE_EXPANSION_LEVEL_CURRENT == nil then return nil end
    return expansionID == LE_EXPANSION_LEVEL_CURRENT
end

local function NormalizeTooltipCandidate(candidate)
    if not candidate then return nil end
    if ArkItemTier.Constants.TrackInfo[candidate] then return candidate end
    local lower = candidate:lower()
    for _, knownTrack in ipairs(TrackNames) do
        if lower == knownTrack:lower() then
            return knownTrack
        end
    end
    return nil
end

local function DetectTooltipLevelLine(lines)
    for _, row in ipairs(lines) do
        local text = row.leftText
        if text then
            local candidate = text:match("%a[%a ]+[Ll]evel:%s*(%a+)")
            local normalized = NormalizeTooltipCandidate(candidate)
            if normalized then return normalized end
        end
    end
    return nil
end

local function DetectTooltipWordMatch(lines)
    for _, row in ipairs(lines) do
        local text = row.leftText
        if text then
            for _, knownTrack in ipairs(TrackNames) do
                if text:find("%f[%a]" .. knownTrack .. "%f[%A]") then
                    return knownTrack
                end
            end
        end
    end
    return nil
end

local function DetectViaTooltip(tooltipGetter)
    if not tooltipGetter then return nil end
    local ok, tooltipInfo = pcall(tooltipGetter)
    if not ok or not tooltipInfo then return nil end
    local lines = tooltipInfo.lines or {}

    local fromLevel = DetectTooltipLevelLine(lines)
    if fromLevel then return fromLevel end
    return DetectTooltipWordMatch(lines)
end

-- Reads the track's visible "current/max" progress off the tooltip (the same
-- "Champion 4/8"-style text the player sees), rather than guessing at
-- undocumented C_ItemUpgrade struct fields that vary by patch. Only counts a
-- line if it also names a known track, so it doesn't false-match unrelated
-- "x / y" text elsewhere in the tooltip (Durability, etc.).
local function DetectUpgradeProgress(tooltipGetter)
    if not tooltipGetter then return nil end
    local ok, tooltipInfo = pcall(tooltipGetter)
    if not ok or not tooltipInfo then return nil end

    for _, row in ipairs(tooltipInfo.lines or {}) do
        local text = row.leftText
        if text then
            local current, max = text:match("(%d+)%s*/%s*(%d+)")
            if current and max then
                for _, knownTrack in ipairs(TrackNames) do
                    if text:find("%f[%a]" .. knownTrack .. "%f[%A]") then
                        return tonumber(current), tonumber(max)
                    end
                end
            end
        end
    end
    return nil
end

-- Returns true/false if we can tell, or nil if the tooltip didn't expose
-- progress info (e.g. items whose track was resolved via bonus ID alone).
local function DetectIsMaxed(tooltipGetter)
    local current, max = DetectUpgradeProgress(tooltipGetter)
    if not current or not max then return nil end
    return current >= max
end

local function IsEquipmentClass(classID)
    if classID == Enum.ItemClass.Armor then return true end
    if classID == Enum.ItemClass.Weapon then return true end
    if classID == Enum.ItemClass.Profession then return true end
    return false
end

local function DetectTrack(details)
    local track = DetectViaUpgradeAPI(details.itemLocation)
    if track then return track end

    track = DetectViaTooltip(details.tooltipGetter)
    if track then return track end

    -- Explicitly not-current-expansion: skip the bonus-ID fallback entirely,
    -- since that's the path vulnerable to ID collisions on old items.
    if IsCurrentExpansionItem(details.itemLink) == false then
        return nil
    end

    return DetectViaBonusIDs(details.itemLink)
end

local function DebugTrack(itemLink, track)
    local db = ArkItemTier.DB
    if not db or not db.debug or not track then return end
    print("|cff00ff00[ArkItemTier]|r", itemLink, "->", track)
end

-- Returns the resolved track name (e.g. "Champion") plus whether it's at max
-- upgrade level (true/false/nil if unknown), or false/false if the item has
-- no track / isn't equipment, or nil if itemLink was missing entirely.
function ArkItemTier.Scanner.Resolve(details)
    local itemLink = details and details.itemLink
    if not itemLink then return nil end

    local cachedTrack, cachedMaxed = ArkItemTier.Cache.Get(itemLink)
    if cachedTrack ~= nil then return cachedTrack, cachedMaxed end

    local classID = select(6, C_Item.GetItemInfoInstant(itemLink))
    if classID and not IsEquipmentClass(classID) then
        ArkItemTier.Cache.Set(itemLink, false)
        return false
    end

    local track = DetectTrack(details)
    local maxed
    if track then
        maxed = DetectIsMaxed(details.tooltipGetter)
    end

    ArkItemTier.Cache.Set(itemLink, track, maxed)
    DebugTrack(itemLink, track)
    return track, maxed
end

local function GetDisplayConfig()
    return ArkItemTier.DB or ArkItemTier.Constants.DefaultConfig
end

local function ResolveDisplayModeText(track, info, mode)
    if mode == "full" then return track end
    if mode == "abbrev" then return info.abbrev end
    if mode == "number" then return info.number end
    return info.short
end

local function ResolveDisplayColor(cfg, info)
    if cfg.useColors then
        if info.color then return info.color[1], info.color[2], info.color[3] end
        return 1, 1, 1
    end
    local c = cfg.customColor or ArkItemTier.Constants.DefaultConfig.customColor
    return c[1], c[2], c[3]
end

-- Lower-case = still has upgrade room, upper-case = at max upgrade level.
-- Doesn't rely on the client font supporting combining diacritics, unlike a
-- Unicode accent mark would.
local function ApplyMaxedCasing(text, maxed)
    if maxed == true then return text:upper() end
    if maxed == false then return text:lower() end
    return text -- unknown: leave the track's default casing alone
end

function ArkItemTier.Scanner.GetDisplayData(track, maxed)
    if not track then return nil end

    local info = ArkItemTier.Constants.TrackInfo[track]
    if not info then
        return { text = track:sub(1, 1), r = 1, g = 1, b = 1 }
    end

    local cfg = GetDisplayConfig()
    local mode = cfg.displayMode or "short"

    local text = ResolveDisplayModeText(track, info, mode)
    if mode ~= "number" and cfg.accentMaxed ~= false then
        text = ApplyMaxedCasing(text, maxed)
    end

    local r, g, b = ResolveDisplayColor(cfg, info)
    return { text = text, r = r, g = g, b = b }
end
