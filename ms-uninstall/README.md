# Microsoft Uninstaller for macOS

A bash script that finds every Microsoft product installed on a Mac, lets you choose which ones to remove, and removes them together with everything they leave behind: launch agents, launch daemons, privileged helpers, sandbox containers, caches and preferences. Anything you keep stays working, because shared components (AutoUpdate, the `UBF8T346G9` group containers, Office fonts) are only offered for removal when nothing you kept still depends on them.

![Discovery screen of ms-uninstall.sh](screenshots/discovery.png)

## Contents

- [Features](#features)
- [Prerequisites](#prerequisites)
- [Quick Start](#quick-start)
- [Options](#options)
- [How It Works](#how-it-works)
- [What It Does Not Remove](#what-it-does-not-remove)

## Features

✅ **Finds apps by bundle ID, not by name** - Windows App, OneDrive and Teams are found even though their names keep changing  
✅ **Whole products** - Each app is expanded into its helpers, updaters and extensions (OneDrive alone has seven bundle IDs)  
✅ **Dependency-aware** - Shared components are kept, with the reason printed, while any app you keep still needs them  
✅ **Orphan sweep** - Microsoft data left behind by apps that are already gone is listed separately  
✅ **Dry run** - `--dry-run` shows the full plan, with sizes, and changes nothing  
✅ **Reversible by default** - Everything moves to `~/.Trash`; `--hard-delete` is opt-in  
✅ **Explicit confirmation** - Nothing is removed until you type `REMOVE`  
✅ **No dependencies** - Runs on the stock `/bin/bash` 3.2, no Homebrew required

## Prerequisites

- **macOS** (Apple Silicon or Intel)
- **Full Disk Access for your terminal app** (System Settings → Privacy & Security → Full Disk Access). Without it macOS blocks access to `~/Library/Group Containers/UBF8T346G9.*`, sizes show as 0 MB, and a real removal fails partway through.
- An administrator account. The script calls `sudo` itself for paths under `/Library` and `/Applications`; do **not** run it as root.

## Quick Start

```bash
# 1. See what is installed and what would be removed. Changes nothing.
./ms-uninstall.sh --dry-run

# 2. Run it for real: pick products, then shared components, then type REMOVE.
./ms-uninstall.sh

# 3. Empty the Trash once you are happy, then restart.
```

When some apps are kept, the shared components they need are shown as `KEPT` together with the app that needs them:

![Shared components kept for Windows App](screenshots/shared-veto.png)

## Options

| Option | Description |
|---|---|
| `-n`, `--dry-run` | Discover and show the plan; change nothing |
| `--select LIST` | Non-interactive product selection: `"1,3,5"`, `"all"` or `"none"`. The final `REMOVE` confirmation is still required |
| `--shared LIST` | Non-interactive shared-component selection, same format. Defaults to `none` when `--select` is used |
| `--hard-delete` | `rm -rf` instead of moving to `~/.Trash`. Irreversible |
| `-h`, `--help` | Show help |

Exit codes: `0` ok, `1` error, `2` usage, `3` cancelled.

## How It Works

1. **Discovery** - Reads `CFBundleIdentifier` from every app in `/Applications`, `/Applications/Utilities` and `~/Applications`, keeps `com.microsoft.*` and `com.skype.*`, expands each into its sibling bundle IDs, and collects every existing path for each ID across `~/Library` and `/Library`.
2. **Selection** - You choose products by number. Everything you don't choose is kept.
3. **Shared components** - Each component declares which bundle IDs need it; any component needed by a kept app is shown as `KEPT` and can't be selected. Office licence entries in the login keychain are only offered when no Office app is kept.
4. **Plan and confirmation** - Every path is listed with its size, files found inside containers' `Data/Documents` are listed so you can copy them out, and you must type `REMOVE`.
5. **Removal** - Apps are quit (the run aborts if one refuses), launch items are unloaded with `launchctl bootout`, paths are moved to the Trash (or deleted), and `cfprefsd` is restarted so cached preferences aren't written back.
6. **Verification** - Remaining Microsoft items and running processes are listed.

A built-in denylist refuses to touch top-level folders such as `/Library`, `~/Library/Containers` or `~/Library/Group Containers` even if a path were ever computed wrongly.

## What It Does Not Remove

- **Package receipts** - `pkgutil --pkgs | grep -i microsoft` still lists them; clear with `sudo pkgutil --forget <id>` if you like.
- **Teams audio driver** - `/Library/Audio/Plug-Ins/HAL/MSTeamsAudioDevice.driver`. Remove with `sudo rm -rf` on that path, then `sudo killall coreaudiod`.
- **Edge profile** - `~/Library/Application Support/Microsoft Edge` is named after the product, not the bundle ID.
- **Managed Macs** - If your Mac is enrolled in MDM, leave Defender, Company Portal and the Intune agent alone; they will be reinstalled and the removal may trigger a compliance alert.

## License

MIT, see the repository [LICENSE](../LICENSE).
