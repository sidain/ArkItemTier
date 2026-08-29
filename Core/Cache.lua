-- ArkItemTier: Item-link keyed tier cache

ArkItemTier = ArkItemTier or {}
ArkItemTier.Cache = {}

-- itemLink -> { track = "Champion", timestamp = GetTime() }
local cache = {}

-- Entries older than this many seconds are considered stale.
local CACHE_TTL = 300 -- 5 minutes

function ArkItemTier.Cache.Get(itemLink)
    local entry = cache[itemLink]
    if not entry then return nil end
    if (GetTime() - entry.timestamp) > CACHE_TTL then
        cache[itemLink] = nil
        return nil
    end
    return entry.track
end

-- Pass nil/false to cache a "no track" result so we don't keep re-scanning
-- items (trinkets, consumables, etc.) that will never have a track.
function ArkItemTier.Cache.Set(itemLink, track)
    cache[itemLink] = { track = track or false, timestamp = GetTime() }
end

function ArkItemTier.Cache.Invalidate(itemLink)
    cache[itemLink] = nil
end

function ArkItemTier.Cache.Clear()
    wipe(cache)
end

function ArkItemTier.Cache.Size()
    local n = 0
    for _ in pairs(cache) do n = n + 1 end
    return n
end
