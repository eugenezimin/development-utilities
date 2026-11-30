# Development Utilities

This repository collects the scripts, application settings, fonts and icons I use to set up and maintain a Mac for development, so that a new machine can be brought to a familiar state in an afternoon and an old one can be kept tidy without hunting for the right tool. Each folder is self-contained and carries its own README with requirements, instructions and an honest account of what the tool does and does not do.

## Contents

### Setting up a Mac

| Folder | What it is |
|---|---|
| [initial-install](./initial-install/) | An interactive zsh installer that restores a complete macOS setup from a package manifest and tracked dotfiles, covering Homebrew and App Store apps, zsh with antidote and starship, fonts, Git, the VS Code and iTerm2 settings below and the usual language toolchains, with checklists for choosing what to install and a `--dry-run` mode |
| [nerd-fonts](./nerd-fonts/) | Monospace coding fonts (Anka/Coder, AudioLink, Nordwand Mono and a Nerd Font–patched Google Sans Mono) together with the Atlassian Sans and Charlie typefaces used in the editor and diagram settings |
| [macOS-icons](./macOS-icons/) | 1024×1024 replacement icons in the macOS 26 Tahoe style for Apple apps, third-party apps and folders, with instructions for applying them |

### Application configs

These five folders live under [application-configs](./application-configs/).

| Folder | What it is |
|---|---|
| [iterm2-config](./application-configs/iterm2-config/) | iTerm2 preferences built around a single Hotkey Window profile, loaded by pointing iTerm2 at the folder |
| [vscode-configuration-dark](./application-configs/vscode-configuration-dark/) | A dark VS Code profile, the matching `settings.json` and `keybindings.json`, and the extension list that the installer reads |
| [draw-io-config](./application-configs/draw-io-config/) | A minimal Draw.io Desktop configuration that sets default shape and connector styles |
| [draw-io-palette](./application-configs/draw-io-palette/) | The "evolution" Draw.io palette, which combines default styles, two color schemes and preset swatches with a shape library and a preview diagram |
| [better-mouse](./application-configs/better-mouse/) | A BetterMouse settings export with button, scroll and per-app mappings for Logitech mice and remaps for the Glove80 keyboards, loaded from BetterMouse's Setting tab |

### Maintenance tools

| Folder | What it is |
|---|---|
| [ms-uninstall](./ms-uninstall/) | Finds every Microsoft product on a Mac by bundle ID and removes the ones you pick together with their launch agents, daemons, helpers and leftovers, while keeping shared components that a remaining app still needs |
| [mail-reminder](./mail-reminder/) | An AppleScript and a `launchd` installer that count flagged Apple Mail messages by flag color every morning and turn the counts into reminders |
| [calendar-cleaner](./calendar-cleaner/) | An interactive Python script that removes events older than a chosen date from an ICS calendar file |
| [git-cleaner](./git-cleaner/) | Deletes a file, such as a leaked `.env`, from the entire history of a Git repository with BFG Repo-Cleaner and then compacts the repository |
| [git-mirror](./git-mirror/) | Clones a repository with every branch and its full history and turns the mirror into a working copy |
| [ip-parser](./ip-parser/) | Extracts IPv4 addresses from logs, looks each one up in WHOIS, optionally filters by country, and prints a Markdown report grouped into /24 subnets |
| [screen-sharing-resolution](./screen-sharing-resolution/) | Switches the virtual display of a High Performance Screen Sharing or Remote Desktop session from the default 1920×1080 to a larger mode such as 2880×1620, by hand or automatically on every connection through a LaunchAgent on the remote Mac |
| [telegram-exporter](./telegram-exporter/) | Saves your whole Telegram history, including chats, contacts and media, through the official API and renders it into browsable web pages and Markdown transcripts, with resumable incremental runs |

## Getting started

Clone the repository and open the folder of the tool you need, because every README describes its own requirements and steps. If you are setting up a fresh Mac, start with [initial-install](./initial-install/), which installs the fonts and restores the iTerm2 and VS Code settings for you.

```bash
git clone git@github.com:eugenezimin/development-utilities.git
cd development-utilities
```

## Requirements

Everything here targets macOS, and the shell scripts run in the zsh or bash that ships with it. A few tools need more than that. calendar-cleaner needs Python 3.6 or newer, telegram-exporter needs Python 3.11 or newer and your own Telegram API key, git-cleaner needs Java 11 or newer, screen-sharing-resolution needs Apple silicon on both Macs and the Xcode Command Line Tools on the remote one, the Draw.io configs need [Draw.io Desktop](https://github.com/jgraph/drawio-desktop/releases), and initial-install installs Homebrew, gum and mas on its own when they are missing. The README in each folder lists the exact prerequisites.

## License

The repository is released under the [MIT License](./LICENSE), and that license covers every folder that does not carry its own. The exceptions are git-mirror, which ships under the [BSD 2-Clause License](./git-mirror/LICENSE), and git-cleaner, which has its own [MIT License](./git-cleaner/LICENSE) file and bundles BFG Repo-Cleaner, a separate project distributed under the GPLv3. The fonts in nerd-fonts belong to their respective authors and are included here for personal use only, so check each font's license before redistributing it.

---

Last updated November 2026
