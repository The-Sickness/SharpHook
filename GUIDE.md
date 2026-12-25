# SharpHook 2.4.0 • WoW Forever

Install a single copy of SharpHook in Interface/AddOns. Keep existing saved variables to retain your journal. Older catches without a recorded last-catch date show Unknown.

## Compact HUD • 2.2.0

Equip a pole and use `/sh layout compact`. Click a tab to expand it. Click again to fold it away. Click Detach and drag the panel by its header. Dock returns it to the HUD. The X closes the panel. A gold tab indicates a floating panel.

- Fishing shows skill, cast success, average bite time and recent items.
- Economy estimates gross value per hour, lure cost, net value and the highest unit price.
- Explorer lists up to three nearby recorded spots. Check means the spot is worth revisiting. Respawn times are estimates.
- Watch shows up to three recent sightings and local danger history. A sighting does not confirm an attack.

Open Looks under `/sh options` for scale, opacity and locking. Detached panels follow HUD visibility and can remain visible alongside Strip or Full. Use `/sh dock` to return to Compact and dock everything. Layout changes made in combat wait until combat ends.

## Goals • 2.3.0

Open `/sh goals` to accept one contract and one personal goal per character. You can work on both together. Only progress made after starting counts. Changing gear or resetting session statistics leaves goals intact. Shift-click an active entry to abandon it and discard its progress.

- The Provider counts 100 successful casts.
- Treasure Hunter counts three notable items, including green or better loot and SharpHook's notable list.
- Master Angler requires 50 successful casts without a getaway or an early pull.
- The Merchant tracks 50 gold of loot at the estimated prices when collected. Changes in market prices do not revalue this contract.
- The Explorer counts catches in five distinct zones.
- Behind Enemy Lines counts 25 catches where the client reports contested territory. If the client provides no status, those catches are skipped.

Click an earned title in Goals to change the title and accent on the Goals panel. These rewards exist only inside SharpHook. Set a custom target with one of the commands below.

| Command | Goal |
| --- | --- |
| `/sh goal catch 75` | Land 75 successful casts |
| `/sh goal item 20 13422` | Collect 20 Stonescale Eels |
| `/sh goal minutes 30` | Fish actively for 30 minutes |
| `/sh goal value 10` | Collect an estimated 10 gold in loot |
| `/sh goal skill 5` | Gain five fishing skill points |

Ctrl-click a catch in Fish to start an item goal at the selected target amount. Switch the completion sound under Sounds.

## Guide • 2.4.0

Open `/sh guide` to browse 29 selected catches. Search by fish, item ID, use or zone. Cycle water type and discovery filters. This zone includes suggested waters and places where your account has recorded that species.

Click a fish to pin it, set a goal, inspect estimated unit value or view its history. The map link appears when catch coordinates are available. Map spots can include shared reports. Collection progress uses only your own account journal. Your existing catches count automatically. Items outside the checklist remain available in Fish.

Skill values use SharpHook's Classic zone estimates. Bite is the estimated starting skill and clean is the estimated skill for avoiding getaways. Water type, custom areas and server changes can affect availability. Timing tips marked Classic are suggestions. The addon never blocks a catch based on the guide.

### Reference sources

- [Icy Veins Forever fishing guide](https://www.icy-veins.com/wow-forever/fishing/) for locations, materials, recipes and tournament information.
- [ForeverDB](https://foreverdb.net/profession/fishing) for client items and reference water data, including [Whimsyfin](https://foreverdb.net/item/251524-whimsyfin).
- [Old Town Exchange](https://oldtown.exchange/items.html) for item IDs.
- [Warcraft Tavern Classic fish list](https://www.warcrafttavern.com/wow-classic/guides/fishing-loot-list/) for supplemental location and timing hints.

SharpHook reads its own local data and game APIs. It does not query these websites while running.
