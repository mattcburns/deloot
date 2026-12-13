# AGENT.md

Guidance for AI coding agents working on **deloot**.

## Overview

**deloot** is a lightweight World of Warcraft Forever (`_forever_`) addon written in Lua that auto-loots **Disenchant** (spell ID `13262`) while leaving the player's global Auto Loot setting untouched, with a minimap toggle button, keybind, slash commands, and persistent settings.

## Repository Structure

- `deloot.toc` — Addon manifest targeting WoW Forever (`## Interface: 16001`) with `## SavedVariables: delootDB`.
- `deloot.lua` — Complete addon implementation (event handling, loot loop, minimap toggle button, slash commands).
- `Bindings.xml` — Registers the **deloot → Toggle Disenchant Auto-Loot** keybind (`deloot_Toggle()`).
- `.pkgmeta` — `BigWigsMods/packager` packaging configuration (`package-as: deloot`).
- `.github/workflows/release.yml` — GitHub Actions workflow that packages and publishes releases on `v*` tag pushes (or `workflow_dispatch`).
- `README.md` — User and release documentation.
- `LICENSE` — MIT License.

## Design Constraints & Conventions

- **WoW Forever only:** Keep `## Interface: 16001` in `deloot.toc`.
- **Never toggle `autoLootDefault` CVar:** Auto-looting must be performed by calling `LootSlot(i)` during `LOOT_READY` / `LOOT_OPENED` after `UNIT_SPELLCAST_SUCCEEDED` for `"player"` with spell ID `13262`. This prevents Auto Loot from ever getting stuck on after a disconnect, `/reload`, or interrupted cast.
- **Shift + Right-Click Disenchant:** Uses a `SecureActionButtonTemplate` overlay (`DIALOG` strata, `RegisterForClicks("AnyDown", "AnyUp")`) with `shift-type2 = "macro"` and `shift-macrotext2 = "/cast Disenchant\n/use <bag> <slot>"`, only shown out of combat when hovering an Uncommon/Rare/Epic weapon or armor item in player bags while no vendor/mail/bank/trade/AH frame is open.
- **Guard against duplicate loot events:** `LOOT_READY` can fire multiple times per loot window. Always check `GetLootSlotInfo(i)` before calling `LootSlot(i)` and reset state on `LOOT_CLOSED`.
- **Keep `deloot.toc` version human-readable:** Because the repository lives directly inside `World of Warcraft/_forever_/Interface/AddOns/deloot`, keep `## Version:` as an explicit semver string (e.g., `1.0.0`) rather than `@project-version@`.
- **Keep packaged zips clean:** Any non-addon repository files (like `AGENT.md`, `.github`, `.pkgmeta`) should remain listed under `ignore:` in `.pkgmeta`.

## Testing & Verification

- In-game Lua edits can be tested with `/reload` in WoW; `.toc` or `Bindings.xml` changes require a full client restart.
- Verify `/deloot`, `/dl`, `/deloot on`, `/deloot off`, `/deloot minimap`, and the minimap button toggle and drag behavior.

## Releasing

1. Update `## Version:` in `deloot.toc` and commit changes to `main`.
2. Tag and push (`git tag -a vX.Y.Z -m "Release vX.Y.Z" && git push origin main --tags`).
3. Verify the `Package and Release` GitHub Action succeeds (`gh run list` / `gh release view vX.Y.Z`).
