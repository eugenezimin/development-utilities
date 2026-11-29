# macOS Icons

This folder collects replacement icons in the style of macOS 26 (Tahoe) for Apple apps, third-party apps, and folders. Every PNG is a 1024 by 1024 image that can be assigned to an app or folder through Finder's Get Info window.

## What's included

All icons live under [macOS 26](./macOS%2026/), split into six folders.

| Folder | Files | Contents |
|---|---|---|
| [Icons-APPS-Apple-1](./macOS%2026/Icons-APPS-Apple-1/) | 31 PNG | Apple apps from Aide-mémoire (Stickies) to Livres (Books), such as Calculatrice, Calendrier, Console, Finder, and Launchpad |
| [Icons-APPS-Apple-2](./macOS%2026/Icons-APPS-Apple-2/) | 31 PNG | Apple apps from Localiser (Find My) to Utilitaire VoiceOver, such as Mail, Messages, Réglages système, Safari, and Terminal |
| [Icons-APPS-Other-1](./macOS%2026/Icons-APPS-Other-1/) | 29 PNG, 1 ICNS | Apps from Affinity Designer to Logic Pro, such as Carbon Copy Cloner, CleanShot X, Firefox, and Little Snitch, plus `AppIconSideload.icns` |
| [Icons-APPS-Other-2](./macOS%2026/Icons-APPS-Other-2/) | 33 PNG | Apps from Memo Widget to xScope, such as Microsoft Word, Motion, Numbers, Pixelmator Pro, and SF Symbols |
| [macOS-Folders](./macOS%2026/macOS-Folders/) | 16 PNG | Standard folders, namely Applications, Desktop, Developer, Documents, Download, Folder, Home, Library, Movies, Music, Pictures, Public, Servers, System, Users, and Utilities |
| [Other-Folders](./macOS%2026/Other-Folders/) | 41 PNG | Folders for topics and app groups, such as Audio, Graphisme, Jeux, NAS, Native Instruments, and Web Design, some with an emoji prefix |

The Apple app icons are named after the French localized app names, so Calculator is `Calculatrice.png`, Calendar is `Calendrier.png`, Preview is `Aperçu.png`, and System Settings is `Réglages système.png`. Several folder names in Other-Folders are French as well. Although the two "Other" folders are mostly third-party apps, they also hold a few Apple apps, among them Logic Pro, Motion, Numbers, and SF Symbols. The generic folder icon is `Folder.png`, and the Downloads icon is `Download.png`, without the final "s".

## Requirements

macOS. The icons are drawn for macOS 26 but can be assigned on any recent version.

## Installation

Each icon is assigned through Finder's Get Info window.

1. Select the app or folder in Finder and press Cmd+I to open its Info window.
2. Drag the PNG onto the small icon in the top-left corner of the Info window. Alternatively, open the PNG in Preview, copy it with Cmd+A and Cmd+C, click the small icon in the Info window, and paste with Cmd+V.
3. To go back to the original icon, click the small icon in the Info window and press Delete.

Changing the icon of an app in `/Applications` may ask for an administrator password, and an app update can restore the original icon.

## Notes

On macOS 26 the system-wide icon appearance (default, dark, clear, or tinted) is set in System Settings > Appearance under Icon & widget style. A custom icon assigned this way is a static image rather than one of Apple's layered app icons, so the system will most likely not re-tint or restyle it, and it will keep the colors of the PNG whichever style is chosen.
