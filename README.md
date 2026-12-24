# PoE2 Price Overlay

[English](README.md) | [Русский](README.ru.md)

A Path of Exile 2 overlay that shows [poe.ninja](https://poe.ninja/poe2/economy) prices directly on stash tab slots and on hover, without clicking or price-checking items one by one.

It is a fork of [Exile-UI](https://github.com/Lailloken/Exile-UI) (formerly Lailloken UI, MIT). The fork extends its **Stash-Ninja** module with a "price on every slot" mode.

## What it does

- **Price on every slot.** Open a fixed-layout stash tab (currency, essences, ritual/omens, runes, delirium, breach, expedition, soul cores, idols, abyss, fragments), hold the omni-key over any item, and every slot gets a badge with its price and a currency icon.
- **Exalted or divine, automatically.** Items worth at least *N* divine orbs (default 1) are priced in divines, cheaper ones in exalted orbs.
- **Hover details.** Hovering a slot shows chaos / exalted / divine equivalents and an optional one-week price history.
- **Fast.** Prices come from the poe.ninja API, are cached locally and refreshed once an hour. Nothing waits on the official trade site.
- **Missing data is visible.** Slots that poe.ninja has no price for are marked with an orange `?`.
- **Russian game client.** Stash prices also work with the game set to Russian.

## How it works (and what it does not do)

- It does **not** read game memory, inject anything or modify game files.
- Stash-Ninja knows the fixed slot layout of each specialized tab (`exile-ui/data/global/[stash-ninja] tabs 2.json`), so it can draw prices onto the grid without inspecting slot contents.
- The overlay is activated by a manual key press (the omni-key copies the hovered item's text to identify the tab), in line with GGG's [third-party policy](https://www.pathofexile.com/developer/docs/index#policy).
- Regular (non-fixed) stash tabs and the inventory are not covered yet.

> GGG does not approve or endorse any third-party tool. Use at your own risk.

## Updates

The built-in updater (settings → *updater*) installs this repository's [Releases](../../releases), not upstream Exile-UI.

- "update auto-check" is on by default: the tool checks for a new release at launch and every 30 minutes, and the menu widget flashes when one is available. Nothing is installed until you click *restart* (or pick a version from the list, which also allows going back to an older one).
- The zip is checked against its published SHA-256 before any file is replaced. Your settings (`ini`, `ini 2`) are kept.
- Only release packages update themselves. A source checkout (no `release.json`) shows the latest version but never installs over itself.
- While this repository is private the check cannot reach GitHub's API: background checks stay silent and a manual refresh reports that the release list could not be downloaded.
- Versions up to 0.2.0 still contain the upstream updater. Update them to a release with this updater by hand once; after that, updates come from here.

## Requirements

- Windows, Path of Exile 2
- **The game client in English or Russian.** Stash tabs and items are recognised by the text the game copies on Ctrl+C. On a **Russian** client only the stash prices work: this fork translates the item header and maps Russian item names back to English ones. The other Exile-UI modules need an English client, as upstream, and other languages are not supported.
- [AutoHotkey **v1.1**](https://www.autohotkey.com/download/ahk-install.exe), 64-bit (v2 will not work)

## Getting started

1. Install AutoHotkey v1.1.
2. Download `PoE2PriceOverlay-<version>-win.zip` from [Releases](../../releases), unpack it and run `Exile UI.ahk` (from a source checkout: `exile-ui/Exile UI.ahk`).
3. In the settings menu, select your league (e.g. *Conquerors of Wraeclast*; use the league-update button if it is missing) and enable **Stash-Ninja**.
4. In game, open a specialized stash tab and hold the omni-key over an item in it.
5. On first use, fine-tune the tab's `grid` value in the Stash-Ninja settings until the badges line up with the slots.

## Settings added by this fork

All of them live in the Stash-Ninja section of the settings menu and are stored in `ini 2/stash-ninja.ini`.

| Setting | Default (PoE2) | Description |
|---|---|---|
| price tags: **on every slot** | on | Tag every slot instead of only those in the active price-range profile. The profile bar is hidden in this mode. |
| **decimal comma** | on | `2,27` instead of `2.27`. |
| **divine from:** | `1` | Price in divines once an item is worth at least this many divines. Type a number and press Enter. |

## Repository layout

```
exile-ui/                      fork of Lailloken/Exile-UI (upstream commit 1562a81)
  modules/stash-ninja.ahk      overlay rendering, poe.ninja price fetching
  modules/settings menu.ahk    Stash-Ninja settings UI, updater page
  modules/_functions.ahk       updater (UpdateCheck, Update_*): installs this repository's releases
  data/global/[stash-ninja] tabs 2.json   fixed slot layouts of PoE2 stash tabs
  data/global/[stash-ninja] names ru 2.json   Russian -> English item names (generated)
  data/ru/client.txt           item-header strings of the Russian client (generated)
tests/ahk/                     AutoHotkey unit tests (harness + expected output)
tests/release/                 tests of the release publishing rules
tools/test.ps1                 load check + unit tests with pinned AutoHotkey v1.1 (tools/get-ahk.ps1)
tools/github_release.py        verified GitHub release publishing and retention
tools/build-ru-names.ps1       rebuilds the Russian name table from the official trade data
tools/build-ru-client.ps1      rebuilds data/ru/client.txt from the English one
releases/                      build.ps1, release notes; see releases/README.md
VERSION                        release version, must match the vX.Y.Z tag
```

The first commit is an unmodified import of upstream. The fork's changes start after it, so `git diff <first-commit>` shows exactly what differs from Exile-UI.

## Checks and releases

```powershell
powershell -ExecutionPolicy Bypass -File tools/test.ps1      # checks only
powershell -ExecutionPolicy Bypass -File releases/build.ps1  # checks + package from HEAD
```

After a game patch or a new league, rebuild the Russian name table with `tools/build-ru-names.ps1` (it reads the trade data of www.pathofexile.com and ru.pathofexile.com, matched by entry id) and commit the result; `-Check` only reports.

GitHub Actions run the same checks on every push. Pushing a `vX.Y.Z` tag that matches `VERSION` builds the package and publishes it as a GitHub release. Details and rules: [releases/README.md](releases/README.md).

The updater reads the published releases through GitHub's API and needs both assets, `PoE2PriceOverlay-<version>-win.zip` and its `.sha256`. In the settings it shows the bullet points of the release notes, and on a Russian client the bullet points under the `## Русский` heading.

## Credits and license

- [Exile-UI](https://github.com/Lailloken/Exile-UI) by Lailloken, MIT License (see `exile-ui/LICENSE.md`).
- Price data by [poe.ninja](https://poe.ninja/).
- Russian item-header strings as shipped by [Exiled-Exchange-2](https://github.com/Kvan7/Exiled-Exchange-2) (MIT); Russian item names from the official PoE2 trade data.
- This project is not affiliated with or endorsed by Grinding Gear Games.
