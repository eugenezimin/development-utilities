# screen-sharing-resolution

When you connect to another Mac in High Performance mode, whether from Screen Sharing or Apple Remote Desktop, macOS creates a "Screen Sharing Virtual Display" on the remote machine, and that display always opens looking like 1920×1080. This folder holds a small tool that gives the session more room by switching the virtual display to a larger mode, either once by hand or automatically every time a session starts.

## Why the session is stuck at 1920×1080

Apple caps a High Performance virtual display at 4K, which means 3840×2160 pixels or 1920×1080 in HiDPI, and the default session uses that HiDPI mode so text stays sharp. A Retina mode that looks like 2560×1440 would need a 5120×2880 backing store, which is beyond the cap, so macOS never offers it, and no setting on either Mac will change that. What the virtual display does offer are larger 1× modes, such as 2624×1696, 2880×1620, 2880×1800 and 3840×2160, which give you more workspace at the cost of text that is drawn without Retina sharpness. The default here is 2880×1620, because it keeps the 16:9 shape of most monitors and gives a little more space than WQHD.

## Requirements

Because the tool only adjusts a High Performance session, it inherits that mode's demands, which are Apple silicon and macOS Sonoma 14 or later on both Macs. The remote Mac also needs the Xcode Command Line Tools, since the installer compiles the Swift source with `swiftc`, and you can add them with `xcode-select --install`.

## Trying a mode by hand

You can run the tool straight from source on the remote Mac while a High Performance session is open, which is the quickest way to see what the larger modes look like before installing anything. The `list` command prints every usable mode of the virtual display and marks the current one with an asterisk, and `set` switches to the size you name.

```bash
ssh remote-mac 'swift - list' < hp-resolution.swift
ssh remote-mac 'swift - set 2880x1620' < hp-resolution.swift
```

The size is the logical "looks like" size, and when both a HiDPI and a 1× variant exist the tool prefers HiDPI unless you add `--1x`, while `--hidpi` insists on the Retina variant and fails if there is none. By default the commands act on every Screen Sharing virtual display that is online, and `--display ID` points them at a specific display instead.

## Applying the mode on every connection

Screen Sharing builds a fresh virtual display for each session, so a mode you set by hand usually reverts the next time you connect. The installer fixes this by compiling the tool into `~/bin/hp-resolution` and adding a LaunchAgent that runs `hp-resolution watch` in your login session. The session still opens at 1920×1080, and about two to four seconds later the agent switches it to your chosen mode. The watcher deliberately never asks macOS about displays itself, because a long-running process keeps the display list it saw at startup and misses every virtual display created after a reconnect. Instead it starts a short-lived `hp-resolution ensure` every two seconds, and each of those sees the displays as they are at that moment. A small state file in `~/Library/Caches/hp-resolution.state` records which virtual displays have already been switched, so each session is changed once, and a session that refuses the change is retried a few times before the agent gives up on it. Copy the folder to the remote Mac and run the installer there, as the user you log in with.

```bash
scp -r screen-sharing-resolution remote-mac:
ssh remote-mac 'zsh screen-sharing-resolution/install.sh'
```

The installer takes an optional size and scale, so `install.sh 2880x1800` or `install.sh 3840x2160 --1x` work as well, and re-running it rebuilds the binary and reloads the agent with the new settings. The agent writes each change it makes to `~/Library/Logs/hp-resolution.log`, and `launchctl print gui/$(id -u)/com.ezi.hp-resolution` shows whether it is running. It needs no administrator rights, and it only touches displays that carry the virtual display's synthetic vendor and model IDs, so a monitor plugged into the remote Mac keeps whatever mode you gave it.

To remove the agent and the binary, run `install.sh --uninstall` on the remote Mac, after which the next session opens at the default 1920×1080 again.

## Limits

The tool can only choose among the modes that macOS already offers for the virtual display, so it cannot conjure a sharp WQHD out of a display that is capped at 4K. If you need Retina text at that size, the way around the cap is to leave High Performance behind, either by connecting in Standard mode to a real or BetterDisplay-made 2560×1440 HiDPI screen on the remote Mac, which looks crisp but moves less smoothly, or by switching to a third-party remote desktop app that draws its own virtual displays. Within a session the agent stays out of your way, so if you pick a different mode in System Settings it keeps that choice until the next connection, because it switches each virtual display only once, right after it comes online.
