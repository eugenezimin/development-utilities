# Draw.io Custom Configuration

This is a global configuration for the Draw.io desktop editor that sets the default style of every vertex (a shape such as a box or ellipse) and every edge (a connector between shapes).

## What's included

[custom-draw-io-config.json](./custom-draw-io-config.json) gives new shapes a transparent fill with a thin, rounded `#6c8ebf` blue outline and matching blue text, while connectors are orthogonal with rounded corners, a `#999999` gray stroke, and gray labels. Both use the Charlie Display font at 11 pt, and the grid and the page view are turned on by default.

## Requirements

- [Draw.io Desktop](https://github.com/jgraph/drawio-desktop/releases)
- The Charlie Display font from [nerd-fonts/Charlie Display](../../nerd-fonts/Charlie%20Display/), installed system-wide

## Installation

1. Launch the Draw.io Desktop application.
2. Open Extras > Configuration...
3. Copy the contents of [custom-draw-io-config.json](./custom-draw-io-config.json) and paste it into the dialog.
4. Click Apply, then restart Draw.io Desktop, because the configuration is loaded only at startup.

## Notes

The sibling [draw-io-palette](../draw-io-palette/) ships the fuller "evolution" style, which adds custom color schemes, preset swatches, and a shape library to the defaults and is applied the same way. Since each configuration replaces the other, only one of them can be active at a time.
