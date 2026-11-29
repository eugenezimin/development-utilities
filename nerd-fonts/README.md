# Fonts

Despite the folder name, only one family here is patched with Nerd Font glyphs (the extra icons and powerline symbols that terminal prompts use). The rest are monospace coding fonts and UI or display typefaces that the configurations in [application-configs](../application-configs/) refer to by name.

## Fonts included

| Folder | Family name | Kind | Notes |
|---|---|---|---|
| [Anka:Coder](./Anka%3ACoder/) | Anka/Coder | Monospace coding font | Regular, italic, bold, and bold italic, plus the same four styles of the Condensed (C87) and Narrow (C75) widths |
| [Anka:Coder Condensed](./Anka%3ACoder%20Condensed/) | Anka/Coder Condensed | Monospace coding font | The four C87 files, identical to those in Anka:Coder |
| [Atlassian Sans](./Atlassian%20Sans/) | Atlassian Sans | UI typeface | Upright and italic variable fonts, split into Latin and Cyrillic files |
| [AudioLink Console](./AudioLink%20Console/) | AudioLink Console | Monospace coding font | Light, Regular, Medium, Demi, and Bold |
| [AudioLink Mono](./AudioLink%20Mono/) | AudioLink Mono | Monospace coding font | Light, Regular, Medium, Demi, and Bold |
| [Charlie Display](./Charlie%20Display/) | Charlie Display | Display typeface | Regular, Semibold, Bold, and Black |
| [Charlie Text](./Charlie%20Text/) | Charlie Text | Text typeface | Thin, Light, Regular, Semibold, Bold, and Black |
| [Charlie Cyrillic](./Charlie%20Cyrillic/) | Charlie Display, Charlie Text | Display and text typefaces | All ten Charlie Display and Charlie Text files, identical to those in the two folders above |
| [Google Mono Sans Nerd](./Google%20Mono%20Sans%20Nerd/) | Google Sans Mono Nerd | Nerd Font–patched monospace font | Eight weights and styles, see its [README](./Google%20Mono%20Sans%20Nerd/README.md) |
| [Nordwand Mono](./Nordwand%20Mono/) | Nordwand Mono | Monospace coding font | 14 OTF files covering Thin, ExtraLight, Light, Regular, Medium, SemiBold, and Bold, each with an italic |

Because the files in Charlie Cyrillic are byte-for-byte the same as those in Charlie Display and Charlie Text, Charlie should be installed from one place or the other, not both. The same holds for the Condensed files, which already ship inside Anka:Coder. Applications list the Google font as "Google Sans Mono Nerd", even though its folder is called Google Mono Sans Nerd.

## Requirements

macOS, or any other system that can install TTF and OTF fonts.

## Installation

The `fonts` step of [initial-install](../initial-install/) offers every folder here whose files are not all in `~/Library/Fonts` yet, and copies the chosen folders there. To install by hand, follow these steps.

1. Double-click a `.ttf` or `.otf` file and click Install in the preview window, or select all files of a folder and drag them into Font Book.
2. Restart the terminal or editor and pick the font in its settings, as [iterm2-config](../application-configs/iterm2-config/) and [vscode-configuration-dark](../application-configs/vscode-configuration-dark/) do.

## License

These fonts are bundled for personal, local convenience. Several are third-party or vendor typefaces, Atlassian Sans among them, that may carry their own redistribution terms, and the folder contains no license files, so the original license or EULA of each font should be checked before redistributing it or using it outside a personal setup.
