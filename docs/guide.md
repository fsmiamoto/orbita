# orbita guide

## Running orbita

Install with `brew install fsmiamoto/tap/orbita`. Homebrew builds the macOS app from source. Run `orbita` to launch it at the notch, or `orbita --preview` to try it 54 pt below the top edge. You can close the terminal.

Right-click the bar and choose **Quit orbita** before changing launch options or upgrading with `brew upgrade fsmiamoto/tap/orbita`. The app leaves SketchyBar alone. If you previously used `./live`, quit that session first and hide SketchyBar separately if needed.

## Start with AeroSpace

Run `command -v orbita` and add that path to the existing `after-startup-command` list in your AeroSpace config. This example uses Homebrew’s default path on Apple Silicon.

```toml
after-startup-command = ['exec-and-forget /opt/homebrew/bin/orbita']
```

## Language

English (US) is the default. Run `ORBITA_LANGUAGE=pt-BR orbita` for Brazilian Portuguese. The clock always uses 24-hour time. Language settings apply only to orbita.

## Shell configuration

Set overrides in your shell before launching orbita.

```sh
ORBITA_AEROSPACE="$(command -v aerospace)" \
ORBITA_SYMBOLS='{"Term":"terminal.fill","Notes":"book.closed.fill","2":"globe"}' \
orbita
```

orbita reads these variables at launch.

| Variable | What it does |
| --- | --- |
| `ORBITA_AEROSPACE` | Sets the absolute path to the CLI. Defaults to `/opt/homebrew/bin/aerospace`, then `/usr/local/bin/aerospace`. |
| `ORBITA_SYMBOLS` | Maps workspace names to SF Symbols. |
| `ORBITA_SVGS` | Maps workspace names to local SVG files. |
| `ORBITA_REDUCE_MOTION=1` | Reduces animation. orbita also respects the macOS Reduce Motion setting. |

## Local SVG overrides

Use exact, case-sensitive workspace names and absolute paths to trusted files.

```sh
ORBITA_SVGS='{"ChatGPT":"/Users/me/Icons/openai.svg","GitHub":"/Users/me/Icons/github.svg"}' \
ORBITA_SYMBOLS='{"GitHub":"chevron.left.forwardslash.chevron.right"}' \
orbita
```

Relaunch after editing files. orbita tries the SVG, then the SF Symbol, then the built-in icon, then the first letter. Unset both icon variables to restore defaults.

### SVG requirements

- The JSON mapping supports up to 64 entries and 32 KiB. Each SVG must be a regular file up to 64 KiB. Paths cannot end in a symlink. URLs and `~` expansion are unsupported.
- Use plain ASCII with a root `<svg viewBox="0 0 24 24">` and direct `<path d="…"/>` children. Omit the XML declaration, comments, entities, CSS, scripts, links and external resources.
- Use up to 128 paths and 4,096 commands in total. Use M/L/H/V/C/S/Q/T/Z in either case. Convert arcs to curves and flatten groups and transforms.
- Use unitless numbers with magnitude up to 100,000 and viewBox dimensions of at least 0.01. Control points can extend up to eight times the longest viewBox side beyond the box. Stroke width can reach twice that side.
- Optional attributes include numeric width and height, fill, stroke, fill-rule, stroke-width, stroke-linecap and stroke-linejoin. Colors can be `none`, `currentColor`, black, white, #RGB or #RRGGBB.
- Core Graphics scales the artwork proportionally into an 18 pt square. All paint becomes one mask, ivory at rest and dark over lavender. Use transparency for cutouts.

## Controls

- **Panels** — Hover to peek, click to pin and click another item to switch. Click again or outside to dismiss. Esc works only when the panel receives the keypress.
- **Workspaces** — Click to switch immediately. orbita shows occupied workspaces and the focused one in AeroSpace order. A dimmed list means AeroSpace is disconnected.
- **Windows** — Click a window title to focus it. Reopen the panel to refresh the list. orbita reads names and titles locally without capturing window contents.
- **Wi-Fi** — Click **Wi-Fi Settings** to open System Settings.
- **Audio** — Choose a default output or drag the volume slider. Volume changes on release. Some outputs have fixed volume. The input is read-only.

## Reading the widgets

A dash or gap means a reading is unavailable. History stays in memory until you quit.

- **Performance** — The graph shows 40 CPU samples, about one per second. CPU or GPU usage of at least 80% turns it yellow, then red after 20 seconds. Critical memory pressure also turns it red. GPU data depends on IOAccelerator. RAM estimates include nonpurgeable internal, wired and compressed pages. Process CPU percentages use one core as the baseline and can exceed 100%.
- **Wi-Fi** — Link rate measures the wireless connection. Traffic includes all data on the interface. The download graph restarts when opened and scales to the recent peak. macOS may hide the network name. orbita never requests location or scans for networks.
- **Battery** — The graph tracks up to 40 minutes of charge at one sample per minute. Health, cycle count and time estimates depend on hardware and macOS.
- **Audio** — CoreAudio reports device information without recording. Audio, battery and network summaries refresh about every three seconds.
- **Clock** — The calendar uses local time. Tokyo and São Paulo use their own time zones. orbita reads no calendar events.

## Development

- `swift run` previews the bar below the notch. Press **Ctrl-C** to quit.
- `make test` runs Swift Testing with Xcode or the standalone Command Line Tools.
- `make app` builds `.build/orbita.app` with an ad hoc signature. Open it with `open .build/orbita.app`.
- `make install` copies the app to `~/Applications` for a local install without Homebrew.
