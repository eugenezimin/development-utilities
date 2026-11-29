# Draw.io Evolution Palette

This folder holds the "evolution" style for the Draw.io desktop editor, which consists of a global configuration that sets default shape and connector styles together with the color picker swatches, and a shape library of ready-made blocks drawn in the same colors.

## What's included

Everything lives in [drawio-evolution-palette](./drawio-evolution-palette/).

| File | Purpose |
|---|---|
| [drawio-configuration.json](./drawio-evolution-palette/drawio-configuration.json) | Global configuration with default vertex and edge styles, two custom color schemes and 24 preset colors |
| [evolution-style.xml](./drawio-evolution-palette/evolution-style.xml) | Shape library (`<mxlibrary>`) with 25 styled shapes |
| [palette-preview.drawio](./drawio-evolution-palette/palette-preview.drawio) | Diagram that lays out every library shape next to its name |

The configuration draws new shapes with a white fill, a `#4076CF` blue outline and `#212936` text in Charlie Text at 11 pt, while connectors are orthogonal with rounded corners and a `#4D5562` slate stroke. It turns the grid and the page view on by default and sets `defaultAdaptiveColors` to `simple`. The color picker gets two 12-swatch schemes, of which the first is the new "evolution" set that pairs every fill and stroke with a matching font color, and the second is the earlier de-neonized set kept for older diagrams. The 24 preset colors run from white through a gray ramp to dark ink and then through red, blue, and green ramps.

The shape library covers the building blocks of an architecture diagram, namely blue and green zone headers, Control Plane and Data Plane containers, blue, green, ink, and light cards, solid blue and slate blocks, a two-line dark bar, a dashed availability-zone frame, a gray section, a badge, an alert banner, slate, blue, and green metric cards, blue, green, and slate arrows, a dashed blue line for Raft links, and a title, subtitle, and divider. Some of the sample labels are in Russian and are meant to be replaced with your own text.

## Requirements

- [Draw.io Desktop](https://github.com/jgraph/drawio-desktop/releases)
- The Charlie Text font from [nerd-fonts/Charlie Text](../../nerd-fonts/Charlie%20Text/), installed system-wide, because the configuration names it as the default font

## Installation

Before overwriting anything, it is a good idea to save the configuration currently shown in Extras > Configuration... to a local file such as `current-configuration.backup.json`, so the previous setup can be restored later. Then apply the configuration and load the library as follows.

1. Launch Draw.io Desktop and open or create any diagram.
2. Open Extras > Configuration..., replace the contents of the dialog with [drawio-configuration.json](./drawio-evolution-palette/drawio-configuration.json), and click Apply.
3. Quit Draw.io Desktop completely and start it again, because the configuration is read only at startup.
4. Open [evolution-style.xml](./drawio-evolution-palette/evolution-style.xml) with File > Open Library, choosing the file from your device. The library appears as its own section in the shape panel on the left, and it can be left open for later diagrams.
5. Optionally, open [palette-preview.drawio](./drawio-evolution-palette/palette-preview.drawio) to see every shape with its name.

## Notes

The configuration replaces whatever was in the Configuration dialog rather than merging with it, so any earlier custom settings have to be merged into the JSON by hand before applying it. For a lighter setup with transparent fills and no color schemes, see the sibling [draw-io-config](../draw-io-config/), which is applied the same way.
