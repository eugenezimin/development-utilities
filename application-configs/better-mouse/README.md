# BetterMouse Configuration

This folder holds a settings export from [BetterMouse](https://better-mouse.com/), the macOS utility that takes over the buttons, wheels and scrolling of third-party mice, so that the same mappings, scroll feel and per-device tweaks can be brought to another Mac with a single import.

## What's included

[bm_cfg_9092.plist](./bm_cfg_9092.plist) is the binary property list that BetterMouse 1.7 (build 9092) writes when its settings are saved to a file. Each of its top-level keys wraps a nested plist for one part of the app, with `appitems` holding the button, key and scroll mappings, `mice` and `keyboards` the per-device settings, `logikeys` the Logitech keyboard options, `config` the app-wide preferences and `ee` a few extra switches, while `ver` records the settings version.

The global profile turns on smooth scrolling and panning with inertia and assigns the mouse's three extra buttons to built-in BetterMouse actions. VS Code and Zed override two of those buttons so that they send Ctrl+- and Ctrl+Shift+-, the shortcuts both editors use to step back and forward through cursor history, which makes the side buttons behave inside code the way they do in a browser. Messages has its own keyboard mapping as well.

The device sections remember five Logitech mice, an MX Master 4, three MX Master 3S units and an M650 L. Every MX Master keeps its ratchet wheel mode, and the three MX Master 3S units use the thumb wheel for horizontal scrolling. On the keyboard side, the two MoErgo Glove80 keyboards send F1 and F2 as display brightness down and up and remap F10 and F11 to Apple vendor-specific keys, while the Logitech MX Keys Mini has its function keys inverted.

The registration email, license flag and trial counter that BetterMouse stores in the `config` section were removed before the file was committed, and every other setting is exactly as exported.

## Requirements

- [BetterMouse](https://better-mouse.com/) 1.7 build 9092, or a build that still reads this settings version
- A BetterMouse license or an active trial on each Mac, because the license is not part of the file

## Installation

Before loading the file, it is a good idea to save the current setup with Save settings to file, because BetterMouse wipes every existing setting before it loads a new one.

1. Open BetterMouse and go to its Setting tab.
2. Click Load settings from file and choose [bm_cfg_9092.plist](./bm_cfg_9092.plist).
3. Connect the mice and keyboards you use, since per-device settings apply only to devices BetterMouse recognizes by name.

## Notes

BetterMouse refuses a file that was saved by a different settings version and reports that the load failed, so after an app update the file may need to be loaded into the matching build and exported again. To refresh this copy after changing the settings, use Save settings to file, delete the `email`, `registered` and `trialLeft` keys from the plist nested under `config` so that the license data stays out of the repository, and replace the file here.
