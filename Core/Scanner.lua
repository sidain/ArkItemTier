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

    return DetectViaBonusIDs(details.itemLink)
end

local function DebugTrack(itemLink, track)
    local db = ArkItemTier.DB
    if not db or not db.debug or not track then return end
    print("|cff00ff00[ArkItemTier]|r", itemLink, "->", track)
end

-- Returns the resolved track name (e.g. "Champion"), or false if the item has
-- no track / isn't equipment, or nil if itemLink was missing entirely.
function ArkItemTier.Scanner.Resolve(details)
    local itemLink = details and details.itemLink
    if not itemLink then return nil end

    local cached = ArkItemTier.Cache.Get(itemLink)
    if cached ~= nil then return cached end

    local classID = select(6, C_Item.GetItemInfoInstant(itemLink))
    if classID and not IsEquipmentClass(classID) then
        ArkItemTier.Cache.Set(itemLink, false)
        return false
    end

    local track = DetectTrack(details)
    ArkItemTier.Cache.Set(itemLink, track)
    DebugTrack(itemLink, track)
    return track
end

local function GetDisplayConfig()
    return ArkItemTier.DB or ArkItemTier.Constants.DefaultConfig
end

local function ResolveDisplayModeText(track, info, mode)
    if mode == "full" then return track end
    if mode == "abbrev" then return info.abbrev end
    return info.short
end

local function ResolveDisplayColor(cfg, info)
    if not cfg.useColors or not info.color then return 1, 1, 1 end
    return info.color[1], info.color[2], info.color[3]
end

function ArkItemTier.Scanner.GetDisplayData(track)
    if not track then return nil end

    local info = ArkItemTier.Constants.TrackInfo[track]
    if not info then
        return { text = track:sub(1, 1), r = 1, g = 1, b = 1 }
    end

    local cfg = GetDisplayConfig()
    local mode = cfg.displayMode or "short"

    local text = ResolveDisplayModeText(track, info, mode)
    local r, g, b = ResolveDisplayColor(cfg, info)
    return { text = text, r = r, g = g, b = b }
end
