# Microsoft Uninstaller for macOS

`ms-uninstall.sh` is a bash script that finds every Microsoft product installed on a Mac, lets you choose which ones to remove, and removes them together with what they leave behind, namely launch agents, launch daemons, privileged helpers, sandbox containers, caches and preferences. Shared components such as AutoUpdate, the `UBF8T346G9` group containers and the Office fonts are handled separately, and each one is offered for removal only when no app you keep matches the bundle IDs it is tied to.

![Discovery screen of ms-uninstall.sh](screenshots/discovery.png)

## Contents

- [Requirements](#requirements)
- [Usage](#usage)
- [How it works](#how-it-works)
- [What it does not remove](#what-it-does-not-remove)
- [License](#license)

## Requirements

The script runs on macOS, on Apple Silicon or Intel, with the stock `/bin/bash` 3.2, and needs neither Homebrew nor any other dependency.

Your terminal app needs Full Disk Access, granted in System Settings, Privacy & Security, Full Disk Access. Without it macOS blocks access to `~/Library/Group Containers/UBF8T346G9.*`, sizes show as 0 MB, and a real removal fails partway through.

You also need an administrator account. The script calls `sudo` itself for paths under `/Library` and `/Applications` and refuses to start when run as root.

## Usage

A dry run shows what is installed and what would be removed without changing anything, and a normal run walks through the same screens before asking for confirmation.

```bash
# 1. See what is installed and what would be removed. Changes nothing.
./ms-uninstall.sh --dry-run

# 2. Run it for real: pick products, then shared components, then type REMOVE.
./ms-uninstall.sh

# 3. Empty the Trash once you are happy, then restart.
```

Products and shared components are picked by number, and the numbers can be separated by commas or spaces (`1,3,5` or `1 3 5`), while `all` and `none` work as well. Nothing is removed until you type `REMOVE`, and by default everything is moved to `~/.Trash` rather than deleted, so it can be restored until the Trash is emptied.

When some apps are kept, the shared components tied to them are shown as `KEPT` together with the app that keeps them.

![Shared components kept for Windows App](screenshots/shared-veto.png)

| Option | Description |
|---|---|
| `-n`, `--dry-run` | Discover and show the plan with sizes, then exit without changing anything |
| `--select LIST` | Non-interactive product selection, such as `"1,3,5"`, `"1 3 5"`, `"all"` or `"none"`. The final `REMOVE` confirmation is still required |
| `--shared LIST` | Non-interactive shared-component selection in the same format. Defaults to `none` when `--select` is used |
| `--hard-delete` | Use `rm -rf` instead of moving to `~/.Trash`. Irreversible |
| `-h`, `--help` | Show help |

The exit codes are `0` for success, `1` for an error, `2` for a usage error, and `3` when the confirmation is cancelled.

## How it works

Discovery reads `CFBundleIdentifier` from every app in `/Applications`, `/Applications/Utilities` and `~/Applications` and keeps those whose ID starts with `com.microsoft.` or `com.skype.`. Apps are found by bundle ID rather than by name, so Windows App, OneDrive and Teams are recognized even though their names keep changing. Each app is then expanded into the sibling bundle IDs of its helpers, updaters and extensions (OneDrive alone has seven), and every existing path for each of those IDs is collected across `~/Library` and `/Library`. Microsoft data in `~/Library` that belongs to no installed app and no shared component is offered as one extra entry, "Orphaned Microsoft leftovers".

You then choose products by number, and everything you do not choose is kept.

Each shared component declares the bundle-ID prefixes it is tied to, and as soon as the ID of any kept app starts with one of them, the component is shown as `KEPT` and cannot be selected. The Office helper data and the Microsoft fonts are tied to Word, Excel, PowerPoint, Outlook and OneNote, and the Office group containers are tied to those apps plus OneDrive, Teams, Windows App, Defender, Company Portal and Skype. AutoUpdate, the shared support files and the remaining launch agents, daemons and privileged helpers use the prefix `com.microsoft.`, which means that keeping any Microsoft app, Visual Studio Code or Edge included, keeps all three. Office license entries in the login Keychain are offered as one more item only when no Office app is kept and at least one other shared component is available for removal.

Before the plan, the script looks inside the `Data/Documents` folder of every container about to be removed and prints how many files it holds, listing the first 10, so that you can copy them out. The plan then lists every path with its size, the total space to reclaim, and the apps being kept. A dry run stops here, and a real run asks you to type `REMOVE`.

Removal starts by quitting the selected apps, and the run aborts if one of them is still running two seconds later. Launch agents and daemons that are about to go are unloaded with `launchctl bootout`, and the `Microsoft AU Daemon` and `Microsoft Update Assistant` processes are stopped with `pkill`. Paths are then moved to the Trash, with a timestamp added when a name is already taken there, or deleted with `--hard-delete`. If the Keychain item was chosen, the generic passwords named `Microsoft Office Identities Cache 3`, `Microsoft Office Identities Settings 3`, `MicrosoftOfficeRMSCredential`, `MSOpenTech.ADAL.1`, `com.microsoft.adalcache` and `Microsoft Office Ticket Cache` are deleted. Finally `cfprefsd` is restarted so that cached preferences are not written back.

The closing verification lists the Microsoft apps, containers, group containers and launch items still on disk, together with any running Microsoft processes, and suggests checking System Settings, General, Login Items for stragglers before restarting.

A built-in denylist refuses to touch top-level folders such as `/Library`, `~/Library/Containers` or `~/Library/Group Containers`, even if a path were ever computed wrongly.

## What it does not remove

The script leaves four kinds of Microsoft data alone.

- Package receipts are not touched, so `pkgutil --pkgs | grep -i microsoft` still lists them. They can be cleared with `sudo pkgutil --forget <id>`.
- The Teams audio driver at `/Library/Audio/Plug-Ins/HAL/MSTeamsAudioDevice.driver` stays. Remove it with `sudo rm -rf` on that path, then run `sudo killall coreaudiod`.
- The Edge profile in `~/Library/Application Support/Microsoft Edge` is not found, because it is named after the product rather than the bundle ID.
- On a Mac enrolled in MDM, the script does not protect Defender, Company Portal or the Intune agent, so leave them unselected, because they will be reinstalled and their removal may trigger a compliance alert.

## License

MIT, see the repository [LICENSE](../LICENSE).
