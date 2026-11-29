# iTerm2 Configuration

This folder holds a complete iTerm2 preferences set built around a single hotkey window, together with an exported copy of that profile and two screenshots.

![iTerm2 view](iterm2-view.png)

## What's included

| File | Purpose |
|---|---|
| [com.googlecode.iterm2.plist](./com.googlecode.iterm2.plist) | Full iTerm2 preferences, which iTerm2 reads when "Load settings from a custom folder or URL" points at this folder |
| [Hotkey Window.json](./Hotkey%20Window.json) | The same profile exported on its own, for importing into an existing iTerm2 setup |
| [iterm2-config.png](./iterm2-config.png) | Screenshot of the custom-folder setting |
| [iterm2-view.png](./iterm2-view.png) | Screenshot of the resulting terminal |

The preferences define one profile, "Hotkey Window", which is also the default profile. It opens a 180 by 50 window on Ctrl+` (modifier flags `262144`, key code `50`), uses Google Sans Mono Nerd Regular at 15 pt, and keeps separate color sets for light and dark mode, a slightly transparent blurred background, unlimited scrollback, and a status bar showing the working directory, git branch, CPU, memory, network, and battery. Because iTerm2 is set to open no windows at startup, the hotkey is the usual way to bring the terminal up. The plist also carries a collection of custom color presets, among them Bluloco Dark and Bluloco Light.

## Requirements

- [iTerm2](https://iterm2.com/downloads.html)
- The Google Sans Mono Nerd font from [nerd-fonts/Google Mono Sans Nerd](../../nerd-fonts/Google%20Mono%20Sans%20Nerd/), installed system-wide

## Installation

The simplest route is the `configs` step of [initial-install](../../initial-install/), which sets `PrefsCustomFolder` to `<repo>/application-configs/iterm2-config` and `LoadPrefsFromCustomFolder` to `true`, after which iTerm2 only needs a restart. To do the same by hand, follow these steps.

1. Open iTerm2 Settings > General > Settings.
2. Enable "Load settings from a custom folder or URL" and point it at this folder.
3. Restart iTerm2.

![Load settings from a custom folder](iterm2-config.png)

To add only the profile to an existing setup instead, use Settings > Profiles > Other Actions > Import JSON Profiles and choose [Hotkey Window.json](./Hotkey%20Window.json).

## Notes

This folder configures the terminal only. The shell itself, with its prompt and plugins, is set up by [initial-install](../../initial-install/) through antidote and starship, and since `iterm2-view.png` was captured with an earlier shell setup, the prompt on a fresh machine may look different from the screenshot. The screenshot `iterm2-config.png` also comes from an older iTerm2 release, where the setting was called "Load preferences from a custom folder or URL" and lived under a Preferences tab.
