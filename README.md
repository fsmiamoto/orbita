<h1 align="center">
  <img src="docs/orbita.svg" width="72" alt=""><br>
  orbita
</h1>

A status bar.

AeroSpace workspaces on the left, system stats, Bluetooth, music and audio controls on the right.

<p align="center">
  <img src="docs/screenshots/bar.png" width="764" alt="Compact bar with AeroSpace workspaces and system widgets">
</p>

<p align="center">
  <img src="docs/screenshots/workspace.png" width="764" alt="Hovering over the Term workspace in AeroSpace shows one cmux window">
</p>
<p align="center">
  <img src="docs/screenshots/peek.png" width="764" alt="Hovering over performance shows CPU, GPU and RAM usage">
</p>
<p align="center">
  <img src="docs/screenshots/calendar.png" width="764" alt="Pinned calendar with local time and clocks for Tokyo and São Paulo">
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
