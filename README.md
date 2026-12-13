# orbita

Standalone notch island for this Mac (macOS 15+, Swift 6, AeroSpace). No installation, Dock icon, startup hook or config rewrite.

```sh
cd ~/Code/orbita
swift build && swift test
.build/debug/orbita           # preview 54 pt below the top, leaves SketchyBar alone
```

Quit with **Ctrl-C** in the launching terminal or right-click the island → **Quit orbita**. Then try the real position:

```sh
cd ~/Code/orbita
./live
```

`live` runs in the foreground. It reads SketchyBar visibility, hides it temporarily, and restores the previous value when orbita exits or the script is interrupted. It never stops SketchyBar. If the wrapper itself is forcibly killed, quit orbita and run `sketchybar --bar hidden=off` to show the existing bar again (`bar-orbit` should still report `d`). For an already clear top edge, `.build/debug/orbita --live` positions only; it does **not** manage SketchyBar.

Tests target this Apple Silicon Mac with Swift 6.3 Command Line Tools. `CLT.xcframework` is only a descriptor and symlink to the installed Testing framework, so SwiftPM’s generated runner can find it too. Check for a printed test count.

## Switching builds manually

Building doesn't reload a running orbita. When ready, quit the old session from its context menu or stop its `./live` in the original terminal. Wait for the wrapper to exit and restore SketchyBar. Preview the new binary, quit the preview, then start `./live` once. To go back to SketchyBar, quit that session the same way. Don't run two live wrappers.

## Language

English (US) is the default and fallback regardless of macOS language. Launch with `ORBITA_LANGUAGE=pt-BR ./live` for Brazilian Portuguese, or `ORBITA_LANGUAGE=en-US ./live` for English. The same prefix works with `.build/debug/orbita`. The clock always uses 24-hour time (09:33, 21:33). Labels, dates and decimal formatting change; local time zone, app/device names, workspace names and window titles are untouched. No system preferences are written.

## Dotfiles

Keep the policy in your shell, not in Swift. Example function (nothing installed):

```sh
orbita() {
  ORBITA_AEROSPACE="$(command -v aerospace)" \
  ORBITA_SYMBOLS='{"Term":"terminal.fill","Notes":"book.closed.fill","2":"globe"}' \
  "$HOME/Code/orbita/live"
}
```

Environment is read on launch. `ORBITA_AEROSPACE` defaults to `/opt/homebrew/bin/aerospace`; use an absolute trusted CLI path. `ORBITA_SYMBOLS` maps exact workspace names to SF Symbols. Invalid overrides fall back to built-ins or the first character. `ORBITA_REDUCE_MOTION=1` forces reduced motion; system Reduce Motion also applies.

## Local SVG overrides

Point exact, case-sensitive workspace names at your own trusted absolute local paths. For example:

```sh
ORBITA_SVGS='{"ChatGPT":"/Users/me/Icons/openai.svg","GitHub":"/Users/me/Icons/github.svg"}' \
ORBITA_SYMBOLS='{"GitHub":"chevron.left.forwardslash.chevron.right"}' \
.build/debug/orbita
```

Use the same environment with `./live`. Files are read once at startup, not watched. Relaunch to change files or remove `ORBITA_SVGS` to disable them; no rebuild. Resolution: usable SVG → valid SF Symbol → Traço → first character. Unset both variables for defaults. Missing, unreadable, empty, invalid or unsupported artwork falls through. No logos bundled.

- JSON object ≤32 KiB, ≤64 entries. Regular local files ≤64 KiB each; no final symlink, URL or `~` expansion.
- Export plain ASCII `<svg viewBox="0 0 24 24">` with direct `<path d="…"/>` children (≤128 paths, ≤4096 commands total). Use M/L/H/V/C/S/Q/T/Z, absolute or relative; convert arcs to curves and flatten groups/transforms first. Unitless numbers (magnitude ≤100000), viewBox dimensions ≥0.01. Keep control points within eight times the longest viewBox side beyond the box and strokes at most twice that side. Optional numeric width/height, fill/stroke (`none`, `currentColor`, black, white, #RGB, #RRGGBB), fill-rule, stroke-width, stroke-linecap and stroke-linejoin. No XML declaration, comments, entities, CSS, scripts, links, external resources or other elements/attributes.
- Core Graphics centers the viewBox proportionally in an 18 pt template. Paint becomes a single mask, ivory at rest and dark over lavender. Use transparent cutouts, not white paint.

## Controls

- Rest the pointer on a glyph or widget for 190 ms to peek. Leave the island to collapse. Click to pin; while pinned, click another item to switch panels. Repeat the click, click outside, or press Esc **if the panel receives it** to dismiss. The nonactivating panel does not install a global keyboard listener. Right-click for Quit.
- One click on a workspace still switches immediately, even when closing its details. Occupied workspaces plus focus (including empty) follow AeroSpace order. Dimmed map = disconnected. The rail is sized for the built-in notch and a short map, not multiple notches or arbitrary counts.
- Workspace details list local app names and window titles (ID if title missing). Click a row to focus by ID. Orbita rechecks workspace, PID and application first, but a window can still disappear between CLI calls. No moves, screenshots or window-content reads. Reopen for a fresh list.
- Click Wi-Fi Settings to open macOS settings. Select an output explicitly to change the default output. The checkmark follows CoreAudio readback, not the click. Volume commits on release; fixed outputs may not allow changes. The input is informational only.

## Local data and limits

- CPU: last 40 samples, about one per second, from Mach host ticks. Yellow: CPU or GPU ≥80%; red: sustained for 20 seconds or critical memory pressure. GPU depends on IOAccelerator; RAM estimates nonpurgeable internal, wired and compressed pages. The top three readable processes use task CPU deltas over about a second while open (% of one core; may exceed 100%). No command lines.
- CoreWLAN signal and transmit link rate are distinct from actual traffic. Interface byte deltas cover all traffic on that interface, not internet speed. Download history rescales to the recent peak and restarts on open; the first rate needs two samples. IPv4 comes from SystemConfiguration. macOS can hide the SSID; no location request or network scan.
- Audio, battery and network summary refresh about every three seconds. CoreAudio provides route metadata without recording. Power Sources supplies charge, source, estimated time (hours:minutes) and health if available; IORegistry may expose cycles. History is in memory only, one charge sample per minute for up to 40 minutes. No extrapolation before launch.
- Gregorian month and today follow local time; Tokyo and São Paulo use their named time zones and show the weekday. No calendar access. Dashes, gaps or unavailable labels indicate missing readings, not zero.
