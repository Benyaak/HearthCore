# HearthCore

Modular Quality-of-Life addon suite for **World of Warcraft: Forever** (`Interface: 16001`), built on native Blizzard APIs with minimal overhead.

## Included Modules

All modules live in one package and can be toggled individually in-game from the AddOns screen or via `/hc`:

### `HearthCore` (Base)
- Shared single-frame event dispatcher and module lifecycle manager (`OnInitialize`, `OnEnable`, `OnDisable`)
- SavedVariables management (`HearthCoreDB`) with per-module defaults and reset support
- Native Blizzard Settings panel (`/hc`, `/hearth`, `/hearthcore`) + Addon Compartment entry

### `HearthCore_Minimap` (Minimap Collector)
- Replaces scattered minimap addon icons with a single clean **HearthCore** minimap button (`LibDataBroker-1.1` / `LibDBIcon-1.0`)
- Left-click toggles the icon drawer; Right-click opens Minimap settings
- **Shift + Right-Click** any icon inside the drawer to exclude it and return it to the minimap
- Configurable columns, icon size, spacing, auto-hide on outside click / icon click, and custom exclusion list
- Combat-safe: drawer can be toggled during combat while deferring new button scans until out of combat

### `HearthCore_Chat` (Chat Utilities)
- **Copy Chat:** Subtle top-right button on chat frames to copy clean, unformatted text
- **Clickable URLs:** Converts `http://`, `https://`, and `www.` links into clickable copy popups (taint-free)
- **Improved Scroll:** `Shift+Scroll` for fast scrolling, `Ctrl+Scroll` for top/bottom, plus a Scroll-to-Bottom indicator
- **Edit Box Tweaks:** Move cursor with Left/Right arrows without holding `Alt`, optional top-of-frame edit box, optional per-character history (30 lines, excluding commands and whispers)
- **Class Colors:** Enables class-colored player names across standard chat channels
- **Keyword Alerts:** Highlights configurable keywords in chat with an optional throttled notification sound
- **Click-to-Target Player:** Hold a configurable modifier + mouse button combination (default `Alt + Left-Click`) on any player name in chat to target them securely out of combat
- **Unclamp & Fade:** Drag chat frames to screen edges and optionally disable text fading

### `HearthCore_BiS` + `HearthCore_BiS_Data` (Best in Slot)
- Native Blizzard-styled window (`PortraitFrameTemplate`, native spec tabs, `InsetFrameTemplate` panes, native tooltips with Shift-Compare, Shift-Click chat linking, and Ctrl-Click Dressing Room preview)
- Automatically detects your character's race, faction, class, level, and active specialization/role (e.g., **Holy**, **Protection**, **Retribution** for Paladin)
- Dynamically scores and ranks the best items for every equipment slot at any target level (`1-60`) with source filters (Dungeons, Raids, Quests, Crafted, Reputation, PvP, Vendors, World/BoE) and Phase 1/2 toggle
- Editable per-spec **Stat Weights** drawer preloaded with class/spec defaults, live BiS recalculation on edit, per-spec SavedVariables persistence, Pawn / `key=value` import & export, and one-click reset to defaults
- Shows exactly where each item is obtained and compares candidates against your currently equipped gear and bags
- Load-on-Demand data addon (`HearthCore_BiS_Data`) keeps memory usage at zero until the BiS window is opened
- Automated offline data pipeline (`python3 scripts/generate_bis_data.py --refresh`) pulls live MIT-licensed WoW: Forever item and source data from `wowsims/forever` and `wago.tools` DB2 metadata

### `HearthCore_Export` (Character Export)
- Exports character profile, equipped gear, bags, cached bank, professions, talents, reputations, and currencies for the **HearthCore** web app
- Produces a single-line versioned Base64 JSON string (`HC1:<base64>`) with an optional **Raw JSON** toggle
- Caches bank contents per character by default. Local saving and export inclusion can be switched off independently
- Configurable include toggles for every data category plus optional full item hyperlink strings
- Open with `/hc export`, `/hc export json`, `/hc export hc1`, or the **Character Export** settings panel

### `HearthCore_QoL` (Quality of Life)
- Open **Notes** with `/hc notes` or from **Quality of Life** settings. Choose **+ New Note**, enter a title, then press Enter to write. Select a title on the left to edit or delete that note. Deletion requires confirmation.
- All characters on the account share the notes and the last selection. Existing single-note text appears under **My Notes**.
- Type above the list to filter by title or content. Press Escape in the search field to clear the filter.
- Use **Pin** beside the title to keep a note above unpinned notes, including in search results. **Unpin** restores its original position.
- Click in the note body and Shift-click an item in your bags to insert its link. Choose **Read** to hover over links for tooltips or click to inspect items. **Edit** returns to the editor.
- Edits update automatically. WoW writes them to `SavedVariables/HearthCore_QoL.lua` on logout or UI reload. Resetting QoL settings preserves your notes.

### `HearthCore_Loot` (Loot Tracker)
- Tracks both **Group Loot** (`START_LOOT_ROLL` + `CHAT_MSG_LOOT` Need/Greed/Disenchant/Pass/Auto-Pass/rolls/winners) and **Master Loot** (announced items + manual `/roll` in `CHAT_MSG_SYSTEM` + automatic award detection)
- **Compact Live Monitor:** Draggable floating overlay that auto-shows when a roll starts, auto-hides after resolution (configurable), can be toggled open at any time even with no active rolls, and includes a scrollable roll history (`All` / `Live` toggle) with full breakdown tooltips on hover
- **Full Loot Tracker Window:** Native Blizzard 2-pane window with **All** / **Group Loot** / **Master Loot** tabs, search by item or player, active-only filter, tie warnings, duplicate-roll audit tooltips, irregular `/roll` range flagging, manual Master Loot roll start, and copyable plain-text roll summaries
- **Master Loot Roll Conventions:** Ranks standard `1-100` rolls as **MS**, badges lower-cap rolls (e.g. `/roll 99` or `/roll 50`) as **OS**, and flags irregular ranges (e.g. `50-100`, `1-1000`) in red
- **Persistent History:** Saved in `HearthCoreDB.modules["Loot"].history` (`WTF/Account/<AccountName>/SavedVariables/HearthCore.lua`), capped at a configurable limit (default `100` items)
- **Optional Chat Integration:** Leaves Blizzard's default roll messages untouched by default; opt-in settings for a concise 1-line local roll summary with clickable `[Details]` link and hiding individual Group Loot choice/roll spam

#### Web App Decoder (`HC1:<base64>`)

```ts
export function decodeHearthCoreExport(input: string) {
  const trimmed = input.trim();
  if (trimmed.startsWith("HC1:")) {
    const bin = atob(trimmed.slice(4));
    const bytes = Uint8Array.from(bin, (c) => c.charCodeAt(0));
    const json = new TextDecoder().decode(bytes);
    return JSON.parse(json);
  }
  return JSON.parse(trimmed); // Raw JSON fallback
}
```

#### Export Payload Shape (`schemaVersion: 1`)

Top-level JSON keys (optional sections are omitted when unchecked in settings):

```json
{
  "schemaVersion": 1,
  "format": "hearthcore",
  "addonVersion": "0.5.1",
  "exportedAt": 1735300000,
  "client": { "version": "...", "build": "...", "interface": 16001, "locale": "enUS", "region": "EU" },
  "character": { "name": "...", "realm": "...", "normalizedRealm": "...", "guid": "...", "faction": "...", "race": "...", "raceFile": "...", "class": "...", "classFile": "...", "level": 60, "sex": 2, "money": 0, "guild": null, "zone": "...", "subZone": "...", "itemLevel": null },
  "equipment": [{ "slotId": 1, "slotName": "HEAD", "itemId": 0, "name": "...", "quality": 4, "itemLevel": 60, "icon": 0, "enchantId": 0, "gems": [], "suffixId": 0, "bonusIds": [], "link": "..." }],
  "bags": [{ "bagId": 0, "name": "...", "numSlots": 16, "freeSlots": 5, "bagType": 0, "containerItemId": null, "items": [] }],
  "bank": { "cached": true, "cachedAt": 1735300000, "containers": [] },
  "professions": [{ "name": "...", "skillLine": 0, "rank": 300, "maxRank": 300, "rankModifier": 0, "icon": 0, "category": "primary" }],
  "talents": { "system": "traits", "specId": 0, "specName": "...", "exportString": "...", "nodes": [] },
  "reputations": [{ "factionId": 0, "name": "...", "reaction": 5, "standing": 0, "min": 0, "max": 0, "atWar": false }],
  "currencies": [{ "currencyId": 0, "name": "...", "quantity": 0, "maxQuantity": 0, "quality": 1, "icon": 0 }]
}
```

## Installation

1. Download the latest release `.zip` from CurseForge or GitHub Releases.
2. Extract into your World of Warcraft Forever directory under `_forever_/Interface/AddOns/` so you have:
   - `HearthCore/`
   - `HearthCore_Minimap/`
   - `HearthCore_Chat/`
   - `HearthCore_BiS/`
   - `HearthCore_BiS_Data/`
   - `HearthCore_Export/`
   - `HearthCore_Loot/`
   - `HearthCore_QoL/`
3. Restart or `/reload` the game.

## Slash Commands

- `/hc` or `/hearth` — Open HearthCore settings
- `/bis` or `/hc bis [level]` — Open the Best in Slot window (optionally previewing a specific level)
- `/bis weights` — Open the Best in Slot window with the Stat Weights editor drawer open
- `/hc status` — Print loaded modules and their status
- `/hc debug` — Toggle debug logging
- `/hc reset <module>` — Reset a module's settings (e.g. `/hc reset Minimap`)
- `/hc export [hc1|json]` — Open the Character Export popup for the HearthCore web app
- `/hc notes` — Toggle your account-wide notepad
- `/hc loot`, `/hcloot`, or `/hcrolls` — Open the Loot Tracker window
- `/hc loot mini` — Toggle the compact Live + History Loot Monitor
- `/hc loot roll [item]` — Start tracking a manual Master Loot roll
- `/hc loot test` — Preview sample Group Loot and Master Loot rolls without saving them (including tie, OS, duplicate, and irregular range)
- `/hc loot clear` — Clear saved loot roll history

## Local Development Build

Libraries are tracked in `Libs/` and verified against `scripts/libs.sha256`. Run the following command or `python -B scripts/build_local.py` to build `dist/HearthCore-local.zip`.

```bash
./scripts/build-local.sh
```

Bundled dependencies include [LibStub](https://repos.wowace.com/wow/libstub/), [CallbackHandler](https://repos.wowace.com/wow/callbackhandler/), [LibDataBroker](https://github.com/tekkub/libdatabroker-1-1) and [LibDBIcon](https://repos.wowace.com/wow/libdbicon-1-0/). Review source changes before updating checksums.

## Automated Releases (CurseForge + GitHub)

1. Add your CurseForge API token as a repository secret named `CF_API_KEY` in **Settings -> Secrets and variables -> Actions**.
2. Tag and push a release:
   ```bash
   git tag v0.1.0
   git push origin v0.1.0
   ```
   - Clean tags (`v0.1.0`) publish as **Release** on CurseForge.
   - Pre-release tags (`v0.1.0-beta.1`) publish as **Beta**.

## License

[MIT](LICENSE) — Copyright (c) 2026 Benyaak
