# deloot

A lightweight World of Warcraft Forever addon that automatically loots when you use **Disenchant**, while leaving your global Auto Loot setting untouched for everything else.

## Features

- **Disenchant-only auto-loot:** Keeps your global Auto Loot setting untouched for normal corpses, chests, and nodes, while automatically looting enchanting materials whenever you cast Disenchant.
- **Shift + Right-Click Disenchant (configurable):** Hold `Shift` and right-click any Uncommon (green), Rare (blue), or Epic (purple) weapon/armor in your bags to Disenchant it directly — complete with a subtle purple slot glow and tooltip hint. Automatically stays out of the way in combat or while vendor, mail, bank, trade, or auction windows are open.
- **Safe by design:** Uses `LootSlot()` on `LOOT_READY` / `LOOT_OPENED` instead of toggling the `autoLootDefault` CVar, so Auto Loot can never get stuck on if you disconnect, reload, or cancel a cast.
- **Easy toggling:**
  - **Minimap button:** Left-click to toggle auto-loot on/off; Right-click to toggle Shift + Right-Click Disenchant on/off. Drag to reposition around the minimap, or hide with `/deloot minimap`.
  - **Slash commands:** `/deloot` or `/dl` to toggle anytime.
  - **Keybinds:** Bind keys under **Key Bindings → deloot** for both Auto-Loot and Shift + Right-Click Disenchant.
- **Persistent settings:** Preferences and minimap button position are saved across sessions via `delootDB`.

## Slash Commands

| Command | Description |
| --- | --- |
| `/deloot` or `/dl` | Toggle Disenchant auto-loot on/off |
| `/deloot on` / `/deloot off` | Explicitly enable or disable auto-loot |
| `/deloot click` (`on` / `off`) | Toggle Shift + Right-Click Disenchant on/off (`shift`, `shiftclick`, `quick` also work) |
| `/deloot minimap` | Show or hide the minimap toggle button |
| `/deloot status` | Show current status |
| `/deloot help` | Show current status and available commands |

## Installation

### CurseForge (Recommended)

Install **deloot** directly from [CurseForge](https://www.curseforge.com/wow/addons/deloot) using the CurseForge app or by downloading the latest release zip from the project page.

### Manual (GitHub Releases)

1. Download the latest `deloot-*.zip` from the [GitHub Releases](https://github.com/mattcburns/deloot/releases) page.
2. Extract the `deloot` folder into your WoW Forever AddOns directory:
   ```
   World of Warcraft/_forever_/Interface/AddOns/deloot
   ```
3. Restart World of Warcraft and make sure **deloot** is enabled in the AddOns menu.

## Development & Releases

Releases are packaged automatically via GitHub Actions using [`BigWigsMods/packager`](https://github.com/BigWigsMods/packager) (`.github/workflows/release.yml` and `.pkgmeta`).

### Creating a new release

1. Bump `## Version:` in `deloot.toc` and commit your changes.
2. Create and push a version tag starting with `v`:
   ```powershell
   git tag -a v1.0.0 -m "Release v1.0.0"
   git push origin main --tags
   ```
3. The **Package and Release** workflow will automatically build and upload the release zip to [GitHub Releases](https://github.com/mattcburns/deloot/releases) and [CurseForge](https://www.curseforge.com/wow/addons/deloot).

### Publishing to CurseForge / Wago / WoWInterface

1. Create the addon project on CurseForge (or Wago Addons / WoWInterface) and copy its project ID.
2. Add the corresponding header(s) to `deloot.toc`:
   ```
   ## X-Curse-Project-ID: <id>
   ## X-Wago-ID: <id>
   ## X-WoWI-ID: <id>
   ```
3. Add the matching API token(s) in your GitHub repository under **Settings → Secrets and variables → Actions** (`CF_API_KEY`, `WAGO_API_TOKEN`, `WOWI_API_TOKEN`).
4. For Wago / WoWInterface, uncomment the corresponding environment variable(s) in `.github/workflows/release.yml`.

## License

[MIT](LICENSE)
