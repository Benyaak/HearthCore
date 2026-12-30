# Changelog

All notable user-facing changes to **HearthCore** are documented in this file.

## [0.5.1] - 2026-12-30

### Changed
- **AddOns list** now shows distinct icons for BiS, BiS Data, Chat, Export, Loot and Minimap so you can identify each module at a glance.

## [0.5.0] - 2026-12-30

### Added
- **Quality of Life** introduces account-wide Notes. Open `/hc notes` or choose **Open Notes** in the module settings. Create and rename notes, edit them side by side with the list, and confirm before deleting. Changes save automatically.
- **Search and pins** let you filter notes by title or content and keep pinned notes first, even in search results.
- **Item links** can be inserted by Shift-clicking an item while editing a note. Choose **Read** to hover over links for tooltips or click to inspect an item.

## [0.4.4] - 2026-12-30

### Changed
- **Loot** now caches roll summaries, combines repeated updates, displays 25 sessions per page and stops the timer when idle. Duplicate rolls show a count and up to five examples.
- **BiS** shares repeated item data and refreshes equipped items without rebuilding the rankings on bag or gear events.
- **Settings and Minimap** reuse controls, build module settings on demand and combine repeated minimap scans.
- **Chat** prepares highlight rules once and limits copied chat to 200 lines. Sent message history is now opt-in per character, including after upgrading. Commands and whispers are excluded. Use the Chat settings to clear previously saved messages.
- **Export** uses less temporary memory and keeps HC1 and JSON compatible. Bank caching and inclusion in exports have separate controls. Added a minimal profile option and a confirmation to clear cached bank data.
- **Builds** use bundled libraries with checksum verification. Automated BiS updates now go to a review branch.

### Fixed
- **Loot** keeps sample rolls separate from real history. Run /hc loot test again to leave the preview. Old sample sessions are removed on enable.
- **BiS** respects zero DPS weights imported from Pawn, avoids duplicate unique weapons and ignores outdated item callbacks.
- **Chat and Minimap** restore modified UI state on disable and defer protected changes until combat ends. Chat preserves hyperlinks and URL escapes.

## [0.4.3] - 2026-12-29

### Changed
- **`HearthCore_Minimap` — Combat-Available Drawer:** Left-clicking the HearthCore minimap icon now opens and toggles the icon drawer during combat (while deferring scans for newly created minimap buttons until leaving combat and skipping protected frames).
- **`HearthCore_Minimap` — Non-Overlapping Default Icon Position:** Moved the default minimap button position to `180°` (9 o'clock / left edge) so it no longer overlaps bottom-left icons such as the Dungeon/Battleground queue button. Existing custom dragged positions are preserved, and `/hc reset Minimap` resets the icon to the new default.

## [0.4.2] - 2026-12-28

### Added
- **AddOns List Icons:** Added `IconTexture` (`Interface\Icons\INV_Misc_Rune_01`) to all sub-module TOC files (`HearthCore_BiS`, `HearthCore_BiS_Data`, `HearthCore_Chat`, `HearthCore_Export`, `HearthCore_Loot`, `HearthCore_Minimap`) so every module displays the HearthCore icon in the in-game AddOns list.

## [0.4.1] - 2026-12-28

### Added
- **`HearthCore_Chat` — Click-to-Target Player:** Hold a configurable modifier + mouse button combination (default: `Alt + Left-Click`) on any player name in chat to securely target them while out of combat.
- **`HearthCore_Chat` — Target Combination Picker:** Added a dedicated key/mouse binding picker in Chat settings supporting any `Alt` / `Ctrl` / `Shift` combination with Left, Right, Middle, Mouse 4, or Mouse 5 click, plus a one-click Reset button.

### Fixed
- **`HearthCore_Loot`:** Replaced non-ASCII separator characters in the Loot Tracker detail pane with ASCII separators for consistent in-game font rendering.

## [0.4.0] - 2026-12-28

### Added
- **New Module — `HearthCore_Loot` (Loot Tracker):**
  - Tracks both **Group Loot** (`START_LOOT_ROLL` + Need/Greed/Disenchant/Pass/Auto-Pass/rolls/winners) and **Master Loot** (announced items + manual `/roll` tracking + automatic award detection).
  - **Compact Live Monitor:** Draggable floating overlay that auto-shows when a roll starts, auto-hides after resolution (configurable), can be toggled open at any time, and includes a scrollable roll history (`All` / `Live` toggle) with full breakdown tooltips on hover.
  - **Full Loot Tracker Window:** Native Blizzard 2-pane window with **All** / **Group Loot** / **Master Loot** tabs, search by item or player, active-only filter, tie warnings, duplicate-roll audit tooltips, irregular `/roll` range flagging, manual Master Loot roll start, and copyable plain-text roll summaries.
  - **Master Loot Roll Conventions:** Ranks standard `1-100` rolls as **MS**, badges lower-cap rolls (e.g., `/roll 99` or `/roll 50`) as **OS**, and flags irregular ranges (e.g., `50-100`, `1-1000`) in red.
  - **Persistent History:** Saved across sessions in `HearthCoreDB` with a configurable history cap (default `100` items).
  - **Optional Chat Integration:** Leaves Blizzard's default roll messages untouched by default, with opt-in settings for a concise 1-line local roll summary with a clickable `[Details]` link and hiding individual Group Loot choice/roll spam.
  - **Slash Commands:** `/hc loot`, `/hcloot`, `/hcrolls`, `/hc loot mini`, `/hc loot roll [item]`, `/hc loot test`, and `/hc loot clear`.

### Changed / Removed
- **`HearthCore_Chat`:** Removed the custom `ChatFrame:AddMessage` wrapper and the **Shorten Channel Names** option in favor of a taint-free `hooksecurefunc` hook on `AddMessage` for the Scroll-to-Bottom indicator.

## [0.3.0] - 2026-12-27

### Added
- **New Module — `HearthCore_Export` (Character Export):**
  - Exports character profile, equipped gear (slot, item ID, quality, ilvl, enchant, gems, suffix/bonus IDs), bags, cached bank contents, professions, talents, reputations, and currencies for the **HearthCore** web app.
  - Produces a single-line versioned Base64 JSON string (`HC1:<base64>`) with an optional **Raw JSON** format toggle inside the export popup.
  - Automatically caches bank contents whenever you open your bank (stored per character in `HearthCoreDB`).
  - Added configurable include toggles for every data category plus optional full item hyperlink strings in **Character Export** settings.
  - **Slash Commands:** `/hc export`, `/hc export hc1`, and `/hc export json`.
- **`HearthCore` (Core):** Added dynamic module slash command registration (`RegisterSlashCommand` / `UnregisterSlashCommand`) so sub-modules automatically appear in `/hc` help output.

## [0.2.1] - 2026-12-13

### Added
- **`HearthCore_BiS` — Custom Stat Weights:**
  - Added an editable per-spec **Stat Weights** side drawer preloaded with class/spec defaults, live BiS recalculation on edit, per-spec SavedVariables persistence, Pawn / `key=value` import & export, and one-click reset to defaults.
  - Added a **Stat Weights** button to the BiS window header (highlighted when custom weights are active), custom weight indicators in item tooltips and window footer, `/bis weights` slash command, and **Edit Stat Weights** / **Reset Custom Weights** buttons in BiS settings.

### Fixed
- **`HearthCore_Minimap`:** Fixed Lua geometry errors (`GetLeft`/`GetRight`/`GetTop`/`GetBottom`/`GetCenter`/`GetRect` returning `nil` on reparented or hidden tray icons) by adding safe geometry fallbacks for collected buttons and validating anchor positions before positioning the drawer.
- **`HearthCore_Minimap`:** Skipped protected frames during `LibDBIcon` scanning to prevent frame protection errors.

## [0.2.0] - 2026-12-13

### Added
- **New Module — `HearthCore_BiS` + `HearthCore_BiS_Data` (Best in Slot):**
  - Native Blizzard-styled Best-in-Slot gear calculator window (`PortraitFrameTemplate`, spec tabs, 2-pane inset layout, native tooltips with Shift-Compare, Shift-Click chat linking, and Ctrl-Click Dressing Room preview).
  - Automatically detects character race, faction, class, level, and active specialization/role.
  - Dynamically scores and ranks the best items for every equipment slot at any target level (`1-60`), comparing Two-Hand vs. 1H + Off-Hand setups and comparing candidates against your currently equipped gear and bags.
  - Added source filters (Dungeons, Raids, Quests, Crafted, Reputation, PvP, Vendors, World/BoE) and a Phase 1/2 toggle.
  - Load-on-Demand data addon (`HearthCore_BiS_Data`) keeps memory usage at zero until the BiS window is opened, populated from live WoW: Forever item and source data.
  - **Slash Commands:** `/bis`, `/hcbis`, and `/hc bis [level]`.

## [0.1.1] - 2026-12-13

### Added
- **`HearthCore` (Core):** Added `/hc enable <module>`, `/hc disable <module>`, and `/hc icons` (minimap drawer diagnostics) slash commands, plus case-insensitive module lookup for `/hc reset`.

### Fixed
- **WoW: Forever (`1.60.1`) Compatibility:** Updated TOC version headers and added secret/inaccessible value guards (`IsAccessibleValue` / `IsAccessibleString`) and `ChatFrameUtil` message filter wrappers.
- **`HearthCore` (Core):** Fixed Settings panel registration, scroll frame fallback, combat-lockdown guard when opening settings, and automatic control refresh when reopening settings panels.
- **`HearthCore_Chat`:** Switched clickable URLs to taint-safe `|Haddon:HearthCoreURL:...|h` hyperlinks via `EventRegistry` (`SetItemRef`), fixed edit box positioning to restore Blizzard's original anchor points when toggled off, and added `ToggleChatColorNamesByClassGroup` fallback for class-colored names.
- **`HearthCore_Minimap`:** Filtered out non-interactive map pins and overlays (`ZGVMarker`, `QuestieFrame`, `HandyNotesPin`, `GatherMatePin`, `HereBeDragons`, `TomTom`, `RSMinimap`, `FarmHud`) and disabled/non-interactive buttons from being collected.
- **`HearthCore_Minimap`:** Fixed drawer icon interactivity and visibility by clearing fixed frame strata/level, suppressing hover-fade animations (`showOnMouseover` / `fadeOut`), disabling dragging while collected, laying out icons after showing the drawer, and restoring full button state when excluded or disabled.

## [0.1.0] - 2026-12-12

### Added
- **`HearthCore` (Base):**
  - Shared single-frame event dispatcher and module lifecycle manager (`OnInitialize`, `OnEnable`, `OnDisable`).
  - SavedVariables management (`HearthCoreDB`) with per-module defaults and reset support.
  - Native Blizzard Settings panel (`/hc`, `/hearth`, `/hearthcore`) with per-module toggles, Addon Compartment entry, and `/hc status`, `/hc debug`, `/hc reset <module>` commands.
- **`HearthCore_Minimap` (Minimap Collector):**
  - Replaces scattered minimap addon icons with a single **HearthCore** minimap button (`LibDataBroker-1.1` / `LibDBIcon-1.0`).
  - Left-click toggles the icon drawer; Right-click opens Minimap settings; **Shift + Right-Click** any icon inside the drawer to exclude it and return it to the minimap.
  - Configurable columns, icon size, spacing, auto-hide on outside click / icon click, custom exclusion list, and combat-safe deferred reparenting.
- **`HearthCore_Chat` (Chat Utilities):**
  - **Copy Chat:** Top-right button on chat frames to copy clean, unformatted text (last 200 lines).
  - **Clickable URLs:** Converts `http://`, `https://`, and `www.` links into clickable copy popups.
  - **Improved Scroll:** `Shift+Scroll` for fast scrolling, `Ctrl+Scroll` for top/bottom, plus a Scroll-to-Bottom indicator.
  - **Edit Box Tweaks:** Move cursor with Left/Right arrows without holding `Alt`, optional top-of-frame edit box, and persistent sent message history (last 30 lines).
  - **Chat Formatting:** Shortened channel prefixes (`[Trade]` -> `[T]`, `[Guild]` -> `[G]`, `[LookingForGroup]` -> `[LFG]`, etc.) and class-colored player names across standard chat channels.
  - **Keyword Alerts:** Highlights configurable comma-separated keywords in chat with an optional throttled notification sound.
  - **Unclamp & Fade:** Drag chat frames to screen edges and optionally disable text fading.
