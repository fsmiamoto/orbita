# orbita guide

## Running orbita

### Applications and Spotlight

On Apple silicon with macOS 15 or later, the Homebrew cask installs `Orbita.app` in Applications. Run these commands for a new install. The trust command applies only to this cask.

```sh
brew trust --cask fsmiamoto/tap/orbita
brew install --cask fsmiamoto/tap/orbita
```

Open **Orbita** from Spotlight or Finder. It runs at the notch without a Dock icon. The download is ad hoc signed and has no Apple notarization. If your Mac requires a notarized download, use the source build below where permitted.

Right-click the bar and choose **Quit orbita** before changing launch options or upgrading. Run `brew upgrade --cask fsmiamoto/tap/orbita`, then reopen the app. The command `orbita` launches the same app. Use `orbita --preview` to try it 54 pt below the top edge.

### Switching from the Homebrew formula

Quit orbita and unlink the old command before installing the cask. Your configuration and installed browser extension stay in place.

```sh
brew update
brew unlink --formula fsmiamoto/tap/orbita
brew trust --cask fsmiamoto/tap/orbita
brew install --cask --adopt fsmiamoto/tap/orbita
orbita --version
```

The `--adopt` option lets Homebrew manage a matching copy already in Applications. If the versions differ, move the older copy out of Applications before installing. Check `~/Applications` as well if Spotlight still shows an older build. Once the cask works, you can remove the unlinked formula with `brew uninstall --formula fsmiamoto/tap/orbita`.

### Building from source

On Intel or Apple silicon, use `brew install --formula fsmiamoto/tap/orbita` with macOS 15+ and Swift 6 (Xcode or Command Line Tools). Start the bar with `orbita` and update it with `brew upgrade --formula fsmiamoto/tap/orbita`. The app leaves SketchyBar alone. If you previously used `./live`, quit that session first and hide SketchyBar separately if needed.

## Start with AeroSpace

Run `command -v orbita` and add that path to the existing `after-startup-command` list in your AeroSpace config. This example uses Homebrew’s default path on Apple Silicon.

```toml
after-startup-command = ['exec-and-forget /opt/homebrew/bin/orbita']
```

To start with Auto-hide enabled, set `auto_hide = true` in orbita’s configuration.

## Configuration

Create `~/.config/orbita/config.toml`. Quit and reopen orbita after changes. The app reads the file once at startup, including when launched from Finder or AeroSpace.

```toml
language = "en-US"
reduce_motion = false
auto_hide = false

[widgets]
bluetooth = true
devin = true

[colors]
background = "#10014E"
foreground = "#F6F4FF"
accent = "#9689FF"

[svgs]
ChatGPT = "chatgpt.svg"
Bots = "icons/bots.svg"

[symbols]
Term = "terminal.fill"
"Work Mail" = "envelope"
```

All settings are optional. Put top-level settings before the tables. Use `pt-BR` for Brazilian Portuguese; English (US) is the default and fallback. The clock always uses 24-hour time. macOS Reduce Motion takes precedence.

The bar stays visible by default. An explicit `auto_hide` setting takes priority over the `--auto-hide` launch flag. The right-click toggle only affects the current session.

Set `bluetooth = false` under `[widgets]` to hide the Bluetooth widget. It’s on by default.

Set `devin = false` under `[widgets]` to hide the Devin widget and stop the extension from reading bot cards. YouTube Music keeps working. Devin is enabled by default when the browser host is installed.

Workspace icons come from your configuration. Use an SVG file in `[svgs]` or an SF Symbol name in `[symbols]`. If both are set, orbita tries the SVG first. Without a valid icon, it shows the first character of the workspace name in uppercase.

Use exact, case-sensitive workspace names. Quote names containing spaces, dots or non-ASCII characters. SVG paths are relative to `~/.config/orbita/` or absolute. Use trusted local files only.

The file supports a small TOML subset with one assignment per line, single- or double-quoted strings, booleans, comments and the tables in this guide. Unknown settings and malformed lines are ignored. Missing or unreadable files and files larger than 64 KiB use defaults.

### Colors

Set `appearance = "auto"` in `[colors]` to follow the macOS light or dark appearance. After restarting orbita once to load the setting, switching macOS appearance updates the bar and open panels immediately. This follows the system appearance, even when the wallpaper changes the menu bar’s tint.

Use `"light"` or `"dark"` for a fixed palette. The default is `"dark"`, so existing configurations keep their colors.

```toml
[colors]
appearance = "auto"

[colors.dark]
background = "#000000"
accent = "#9689FF"

[colors.light]
background = "#F6F4FF"
accent = "#5930BF"
```

Both palettes work without overrides. To customize them, use quoted `"#RRGGBB"` values. Each color in the selected palette overrides the same setting in `[colors]`. Use shared settings only for colors you want in both modes.

- `background` fills the bar and panels. The dark palette defaults to black to blend into the notch. The light palette defaults to `"#F6F4FF"`.
- `foreground` sets the text and icons.
- `accent` highlights the active workspace, controls, calendar and normal CPU graph. A short underline follows the focused icon. The selected date uses contrasting text on the accent.

Orbita chooses default text, highlights, controls and graph colors based on the brightness of the resulting background. Explicit colors take precedence. Invalid values are ignored individually.

### Environment overrides

For direct executable launches, `ORBITA_LANGUAGE`, `ORBITA_REDUCE_MOTION` (`1` or `0`), `ORBITA_SYMBOLS` and `ORBITA_SVGS` override the corresponding setting or entire table. The two mappings take JSON objects; environment SVG paths must be absolute. Prefer the file for app launches. `ORBITA_AEROSPACE` remains an environment-only override for the trusted CLI executable (default `/opt/homebrew/bin/aerospace`, then `/usr/local/bin/aerospace`).

### SVG requirements

- The SVG table supports up to 64 entries. Environment mappings are limited to 64 entries and 32 KiB. Each SVG must be a regular file up to 64 KiB. Entries in `config.toml` can be symlinks to regular files, such as links created by GNU Stow. Environment paths cannot end in a symlink. URLs and `~` expansion are unsupported.
- Use plain ASCII with a root `<svg viewBox="0 0 24 24">` and direct `<path d="…"/>` children. Omit the XML declaration, comments, entities, CSS, scripts, links and external resources.
- Use up to 128 paths and 4,096 commands in total. Use M/L/H/V/C/S/Q/T/Z in either case. Convert arcs to curves and flatten groups and transforms.
- Use unitless numbers with magnitude up to 100,000 and viewBox dimensions of at least 0.01. Control points can extend up to eight times the longest viewBox side beyond the box. Stroke width can reach twice that side.
- Optional attributes include numeric width and height, fill, stroke, fill-rule, stroke-width, stroke-linecap and stroke-linejoin. Colors can be `none`, `currentColor`, black, white, #RGB or #RRGGBB.
- Core Graphics scales the artwork proportionally into an 18 pt square. All paint becomes one mask, tinted with the foreground color at rest and with the accent on the active workspace. Use transparency for cutouts.

## Controls

- **macOS menu bar** — Hold the pointer against the top edge for about 0.3 seconds. Orbita steps aside until the pointer leaves the menu bar, even with Auto-hide off.
- **Auto-hide** — Right-click the bar and toggle **Auto-hide** for this session. When enabled, switching workspaces shows the bar for 1.5 seconds. Move the pointer to the top edge near the center of the screen to bring the bar back. Pinned panels stay visible until dismissed.
- **Full screen** — When an app fills Orbita’s display, the bar hides even with Auto-hide off. Hover where the bar normally sits to bring it back. It stays visible while you hover or keep a panel pinned. For the macOS menu bar, hold the top edge to either side of Orbita. Leaving full screen restores your usual Auto-hide setting.
- **Widgets** — Hover to peek, click to pin and click another widget to switch. Click again or outside to dismiss. Esc works only when the panel receives the keypress.
- **Workspaces** — Hover to preview. Click to switch workspaces and close any open panel. orbita shows occupied workspaces and the focused one in AeroSpace order. A dimmed list means AeroSpace is disconnected.
- **Windows** — Option-click a workspace to pin its window list without switching workspaces. Click a window title to focus it. Reopen the panel to refresh the list. orbita reads names and titles locally without capturing window contents.
- **Wi-Fi** — If macOS hides the network name, click Wi-Fi in **Orbita.app**, choose **Show network name** and allow location access. If you previously declined, choose **Location Settings**. Bare executables cannot request permission. **Wi-Fi Settings** opens System Settings.
- **Bluetooth** — Hover to see the connected device with the lowest reported charge. Click to see all paired devices, connected first. In `Orbita.app`, use **Connect** or **Disconnect** next to a device. macOS may ask for Bluetooth access on the first action. Use **Bluetooth Settings** to pair a new device, change radio power or manage devices that don’t support direct controls. Bare executables (`swift run` and the source formula) show the list and Settings shortcut only.
- **Music** — Install [media-control](https://github.com/ungive/media-control) with `brew install media-control` and restart orbita. Hover over the cover or note for the track and artist. Click for album art, playback progress when available and media controls (previous, play/pause, next). Controls pick up the cover color. A note stands in for missing artwork. Available controls and artwork depend on the player. Orbita listens for playback changes while running and keeps the current track and a thumbnail in memory. It stores no listening history.
- **Audio** — Choose a default output or drag the volume slider. Volume changes on release. Click the speaker to mute or unmute when the output supports it. Some outputs have fixed volume. The input is read-only.

### Browser extension

One optional [Orbita extension](../Browser/Orbita) connects both YouTube Music and Devin. Quit the running copy of orbita. With the Homebrew cask, run these commands after installing or upgrading.

```sh
orbita --install-browser
orbita
```

With the source formula, use the installer in its Homebrew prefix.

```sh
"$(brew --prefix fsmiamoto/tap/orbita)/libexec/scripts/install-browser"
orbita
```

For a source build, run these commands from the repository root.

```sh
make app
./scripts/install-browser
open .build/orbita.app
```

In Brave or Chrome, open `brave://extensions` or `chrome://extensions` and enable **Developer mode**. Click **Load unpacked** and choose the folder printed by the installer. If you already have **Orbita** or **Orbita · YouTube Music**, click **Reload** on that extension instead. The extension keeps the same ID. Reload existing tabs for the two sites.

The extension runs only on `music.youtube.com` and `app.devin.ai`. Each widget gets updates through a separate local [Native Messaging](https://developer.chrome.com/docs/extensions/develop/concepts/native-messaging) connection. Either site can be used on its own.

### YouTube Music

Click the cover or note to see up to 12 upcoming songs when the player supplies a queue. Scroll **Up next** to browse and select a song, drag the progress bar to seek or click the thumb to toggle a like on your signed-in account. YouTube Music starts pinned so a video in another tab won't take over the controls. Unpin it to follow the macOS media session when `media-control` is available. Closing the music tab restores the standard player.

The extension reads the visible player and queue. Orbita fetches thumbnails from Google image hosts and keeps the current queue in memory. YouTube layout changes can affect the controls.

### Devin

Open [Devin Home](https://app.devin.ai/) and leave the tab open with **Your Bots** visible. You can switch to other tabs.

The badge counts bots with unread messages in that section. Hover for the first preview, click to pin the list and select a bot to read its preview. **Open in Devin** opens the selected bot in a new tab in the same browser. An empty list means no unread cards were found. A dim icon means the home page is disconnected. If you use multiple organizations, the most recently focused connected home supplies the list.

The extension reads up to 32 unread cards under the English **Your Bots** heading. The count excludes sessions, pull requests and bots outside that section. It does not determine whether a reply is needed. The page layout, background tab suspension and the freshness of the home page can affect the result.

The extension waits for orbita to confirm that Devin is enabled before reading bot cards. Only bot IDs, names and short previews go to the local app. Orbita keeps them in memory and clears them on disconnect.

### Removing the extension

Remove Orbita from the browser, delete the files below and restart orbita. On macOS, [Brave uses Chrome’s native host directory](https://brave.github.io/bravebot/customize/mcp/brave/).

- `~/Library/Application Support/Google/Chrome/NativeMessagingHosts/app.orbita.youtube_music.json`
- `~/Library/Application Support/Google/Chrome/NativeMessagingHosts/app.orbita.devin.json`
- `~/Library/Application Support/orbita/youtube-music-host`
- `~/Library/Application Support/orbita/devin-host`

The installer also copies the extension to `~/Library/Application Support/orbita/Browser` or reuses the existing `YouTubeMusic` folder there. You can delete that copy after removing the extension.

## Reading the widgets

A dash or gap means a reading is unavailable. History stays in memory until you quit.

- **Performance** — Each dot column shows one of the last seven CPU readings, newest on the right. Each lit dot represents up to 20%; zero stays dim. Hover for CPU, GPU and RAM. Pin to see up to 40 samples (about one per second) and the busiest processes. Click or drag across the bars to read CPU usage and seconds before the latest sample. Live readings keep updating. CPU or GPU usage of at least 80% turns it yellow (amber on light backgrounds), then red after 20 seconds. Critical memory pressure also turns it red. GPU data depends on IOAccelerator. RAM estimates include nonpurgeable internal, wired and compressed pages. Process CPU percentages use one core as the baseline and can exceed 100%.
- **Wi-Fi** — Link rate measures the wireless connection. Traffic includes all data on the interface. Orbita keeps the last 40 traffic samples in memory using the existing one-second performance timer. Download bars rise above the center line and upload bars extend below it. Each direction scales to its own peak. Hover over a column to see both rates. Orbita reads the network name only while you preview or open Wi-Fi. It never requests coordinates or scans for networks.
- **Bluetooth** — Orbita reads the local macOS Bluetooth report while the panel is open and after a connection request. It doesn’t scan for nearby devices. Charge levels appear only when macOS reports them, including separate earbuds and case when available. Yellow means 20% or less, red 10% or less.
- **Battery** — A lightning bolt appears only while the Mac is charging. The graph tracks up to 40 minutes of charge at one sample per minute. Health and cycle count appear when System Information reports them. Orbita hides ambiguous health readings such as “Check Battery.”
- **Audio** — CoreAudio reports device information without recording. Audio, battery and network summaries refresh about every three seconds.
- **Clock** — Hover for the local date and time. Pin, browse months with the arrows and select a local date. Click either city to change its time zone (defaults: Tokyo and São Paulo). Choose Curitiba for the Jardim Botânico greenhouse on São Paulo time. Drag the ruler up to 12 hours either way in 15-minute steps. Both cities show the same instant. Picking a date or moving the ruler pauses the comparison; **Now** returns to live time. Choices last until you quit. orbita reads no calendar events.

## Development

- `swift run` previews the bar below the notch. Press **Ctrl-C** to quit.
- `make check` runs the same checks as CI on macOS with Xcode 26.3 (Swift formatting, tests and app packaging).
- `make format` applies Swift formatting. `make lint` reports violations without editing files.
- `node --test Browser/test.cjs` checks the extension with Playwright and its Chromium installed. It uses local fixtures.
- `make test` runs Swift Testing with Xcode or the standalone Command Line Tools.
- `make app` builds `.build/orbita.app` with an ad hoc signature. Open it with `open .build/orbita.app`.
- `make cask` builds and verifies the Apple silicon cask archive under `.build/`. Upload it to the matching release and update the version and SHA-256 in the tap’s `Casks/orbita.rb`. To package an existing release build from the same sources, run `./scripts/package-cask /path/to/orbita.app`.
- `make install` copies the app to `~/Applications` for a local install without Homebrew.
