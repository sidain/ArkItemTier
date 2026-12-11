# ArkItemTier

Adds upgrade-track letter badges (Explorer/Adventurer/Veteran/Champion/Hero/Myth, plus PvP ranks) to item icons in [ArkInventory](https://www.curseforge.com/wow/addons/ark-inventory) — bags, bank, and guild vault. Same idea as ItemTier, but hooks ArkInventory's own item-frame API instead of Blizzard's container frames, since ArkInventory replaces those entirely.

## Features
- Colored letter badge in the corner of each item icon (bags, bank, guild vault, offline alts)
- Three detection methods in priority order: `C_ItemUpgrade` API → tooltip scan → bonus-ID lookup table (only for current-expansion items, to avoid false positives on old/transmog gear)
- Display modes: short (`V`), abbreviated (`Vet`), full (`Veteran`), number (`3`)
- Subtle white glow behind every badge for legibility over any icon
- Badge shown lower case while the item can still be upgraded, upper case once it's at its track's max level (togglable)
- Configurable badge corner, font size, and pixel offset — via sliders or type-in boxes
- When color-coding is off, a color picker lets you set a single custom badge color (defaults to white)
- Settings panel under **Options → AddOns → ArkItemTier**, including a legend for what each letter means
- Per-item-link caching (5-minute TTL); update work is batched across ticks instead of one big synchronous pass, and only runs when ArkInventory actually reports a frame changed — no polling of bag events

## Requirements
- [ArkInventory](https://www.curseforge.com/wow/addons/ark-inventory)

## Installation
1. Unzip into `World of Warcraft/_retail_/Interface/AddOns/`
2. Enable **ArkItemTier** in the AddOns list

## Slash Commands
```
/arkitemtier                 Open the options panel
/arkitemtier enable|disable
/arkitemtier mode short|abbrev|full
/arkitemtier colors on|off
/arkitemtier anchor TOPLEFT|TOPRIGHT|BOTTOMLEFT|BOTTOMRIGHT
/arkitemtier offset <x> <y>
/arkitemtier debug on|off
/arkitemtier refresh
/arkitemtier status
```

## Badge Legend

| Letter | Track | Letter | Track |
| ------ | ----------- | ------ | --------- |
| E | Explorer    | C | Champion |
| A | Adventurer  | H | Hero |
| V | Veteran     | M | Myth |

PvP gear uses rank initials instead: As (Aspirant), Co (Combatant), Ch (Challenger), Ri (Rival), Du (Duelist), Gl (Gladiator).

## Known Limitations
- Character-panel equipped slots aren't badged (ArkInventory doesn't touch those frames — separate hook needed if wanted)
- Bonus-ID fallback table needs re-checking each season if the API/tooltip methods ever fail to resolve current-season gear
