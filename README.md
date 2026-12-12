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
- Combat-safe: defers frame reparenting until out of combat

### `HearthCore_Chat` (Chat Utilities)
- **Copy Chat:** Subtle top-right button on chat frames to copy clean, unformatted text
- **Clickable URLs:** Converts `http://`, `https://`, and `www.` links into clickable copy popups (taint-free)
- **Improved Scroll:** `Shift+Scroll` for fast scrolling, `Ctrl+Scroll` for top/bottom, plus a Scroll-to-Bottom indicator
- **Edit Box Tweaks:** Move cursor with Left/Right arrows without holding `Alt`, optional top-of-frame edit box, persistent sent message history (last 30 lines)
- **Clean Formatting:** Shortened channel prefixes (`[Trade]` -> `[T]`, `[Guild]` -> `[G]`, `[LookingForGroup]` -> `[LFG]`, etc.) and class-colored player names
- **Keyword Alerts:** Highlights configurable keywords in chat with an optional throttled notification sound
- **Unclamp & Fade:** Drag chat frames to screen edges and optionally disable text fading

## Installation

1. Download the latest release `.zip` from CurseForge or GitHub Releases.
2. Extract into your World of Warcraft Forever directory under `_forever_/Interface/AddOns/` so you have:
   - `HearthCore/`
   - `HearthCore_Minimap/`
   - `HearthCore_Chat/`
3. Restart or `/reload` the game.

## Slash Commands

- `/hc` or `/hearth` — Open HearthCore settings
- `/hc status` — Print loaded modules and their status
- `/hc debug` — Toggle debug logging
- `/hc reset <module>` — Reset a module's settings (e.g. `/hc reset Minimap`)

## Local Development Build

Because external libraries (`LibStub`, `CallbackHandler-1.0`, `LibDataBroker-1.1`, `LibDBIcon-1.0`) are fetched at package time via `.pkgmeta`, run the local build script to produce a complete test `.zip` in `dist/HearthCore-local.zip`:

```bash
./scripts/build-local.sh
```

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
