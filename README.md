# Development Utilities

A curated collection of automation scripts, configuration tools, and utilities designed to streamline development workflows and system setup on macOS.

## Contents

### System Configuration

- **[initial-install](./initial-install/)** - Interactive script that restores a complete macOS setup (Homebrew and App Store apps, zsh with antidote + starship, fonts, Git, VS Code/iTerm2 settings, dev toolchains), with runtime checklists to pick what to install

- **[iterm2-config](./iterm2-config/)** - Pre-configured iTerm2 settings and profiles for a production-ready terminal experience, including hotkey window setup and theme configurations

- **[nerd-fonts](./nerd-fonts/)** - Collection of patched programmer fonts with extended glyph support for powerline, devicons, and other terminal enhancements

- **[ms-uninstall](./ms-uninstall/)** - Finds every Microsoft product on a Mac by bundle ID and removes the ones you pick together with their launch agents, daemons, privileged helpers and leftovers, keeping any shared component that an app you kept still needs; `--dry-run` shows the full plan first

- **[mail-reminder](./mail-reminder/)** - AppleScript that counts flagged Apple Mail messages by flag color/category and creates daily Reminders app entries summarizing the counts, ideal for scheduling via `launchd`

### Development Tools

- **[git-cleaner](./git-cleaner/)** - Repository maintenance utility using BFG Repo-Cleaner for removing sensitive data, large files, and cleaning Git history

- **[git-mirror](./git-mirror/)** - Another repository cloning utility allowing to clone the WHOLE git repository, including WHOLE history from ALL branches. Beware: repositories might be too heavy in size!

- **[ip-parser](./ip-parser/)** - Extract public IPs from logs, enrich them via WHOIS lookups, filter by country, and aggregate into /24 subnets with Markdown reporting

### Productivity Scripts

- **[audio-scripts](./audio-scripts/)** - Swift utilities for managing macOS audio device configurations, including sample rate optimization for USB audio devices

- **[calendar-cleaner](./calendar-cleaner/)** - Python utility for filtering ICS calendar files by date, designed to manage large calendars and remove historical events while preserving metadata

- **[draw-io-config](./draw-io-config/)** - JSON configuration file for Draw.io editor. Should be applied through `Extras->Configuration...` menu.

- **[draw-io-palette](./draw-io-palette/)** - Custom Draw.io configuration that sets de-neonized default shape and edge styles, a cohesive color palette, and preset color swatches. Applied via `Extras->Configuration...` in the Draw.io desktop app.

- **[vscode-configuration-dark](./vscode-configuration-dark/)** - Configuration file for Visual Studio Code editor. It contains a profile to configure a Dark Theme with few customizations and list of necessary extentions.

- **[macOS-icons](./macOS-icons/)** - nice extended version of macOS 26 Tahoe icons in form of PNG images of 1024x1024 pixels with short instruction how to change the tint in the system.

- **[conversation-parser](./conversation-parser/)** - a very simple Rust application allowing to parse input text and format it into markdown after SaluteJazz conversation transcription.

## Getting Started

Each utility includes its own detailed documentation with installation instructions, usage examples, and troubleshooting guides. Navigate to the specific tool's directory and refer to its README file for complete information.

## Requirements

- macOS (Intel or Apple Silicon)
- Python 3.6+ (for Python-based utilities)
- Bash/Zsh shell (for shell scripts)
- Specific tools may have additional prerequisites detailed in their respective READMEs. Each utility includes its own detailed documentation. See individual README files for specific usage instructions, requirements, and features.

## License

This repository is under MIT License if not specified directly by nested utility. See individual LICENSE files in each utility directory for specific licensing information.

---

**Last Updated**: July 2026

