<h1 align="center">
  <img src="docs/orbita.svg" width="72" alt=""><br>
  orbita
</h1>

A macOS status bar that fits around the MacBook notch. Switch AeroSpace workspaces on the left. On the right, hover over a widget for a preview or click to keep its controls open.

<p align="center">
  <img src="docs/screenshots/bar.png" width="812" alt="Orbita with AeroSpace workspaces on the left and system widgets on the right">
</p>
<p align="center">
  <img src="docs/screenshots/music.png" width="812" alt="YouTube Music controls tinted to match the album cover, with three upcoming tracks">
</p>
<p align="center">
  <img src="docs/screenshots/wifi.png" width="812" alt="Wi-Fi network name, local IP and a traffic graph with downloads above the center line and uploads below">
</p>

## Install

On Apple silicon with macOS 15 or later, install Orbita in Applications and open it from Spotlight.

```sh
brew trust --cask fsmiamoto/tap/orbita
brew install --cask fsmiamoto/tap/orbita
```

Already using the formula, or on an Intel Mac? See [installation and migration](docs/guide.md#running-orbita).
Install [AeroSpace](https://github.com/nikitabobko/AeroSpace) to see your workspaces.

For the optional music widget, run `brew install media-control` and restart orbita.
One optional [browser extension](docs/guide.md#browser-extension) adds YouTube Music controls and unread Devin bot previews in Brave or Chrome.

Right-click the bar to quit. [Startup and configuration](docs/guide.md)

## Explore the bar

**Bluetooth and sound** · Check individual earbud batteries, connect paired devices, mute the current output or switch speakers.

<p align="center">
  <img src="docs/screenshots/bluetooth.png" width="812" alt="Paired Bluetooth devices with earbud, case and keyboard charge levels">
</p>
<p align="center">
  <img src="docs/screenshots/sound.png" width="812" alt="Volume and mute controls next to the available audio outputs">
</p>

**Devin** · Select an unread bot to read its latest message alongside the inbox.

<p align="center">
  <img src="docs/screenshots/devin.png" width="812" alt="Three unread bots with the selected bot’s preview and a link to Devin">
</p>

**Battery** · Follow the last 40 minutes of charge and see health and cycle count when macOS reports them.

<p align="center">
  <img src="docs/screenshots/battery.png" width="812" alt="Charge dial, recent battery history, time remaining, health and cycle count">
</p>

**Calendar** · Drag the time ruler to compare two cities or pick a date to plan ahead.

<p align="center">
  <img src="docs/screenshots/calendar.png" width="812" alt="Calendar and illustrated clocks for Tokyo and São Paulo">
</p>

<details>
<summary>Workspace and performance previews</summary>

<p align="center">
  <img src="docs/screenshots/workspace.png" width="812" alt="Hovering over the Term workspace shows one cmux window">
</p>
<p align="center">
  <img src="docs/screenshots/peek.png" width="812" alt="Hovering over the performance meter shows CPU, GPU and RAM usage">
</p>
</details>

Screenshots use sample data. See the [widget guide](docs/guide.md#reading-the-widgets) for details on metrics and permissions.
