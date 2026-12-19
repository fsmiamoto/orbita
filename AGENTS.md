# orbita

## Where to make changes

- For hover and click behavior, trace events from `Island.swift` into `Drawer.swift`.
  The panel stays inactive. Test both the panel state and the AeroSpace action.
  Option-click pins the window list without switching workspaces.
- Keep blocking AeroSpace calls off the main actor. See `Spaces.swift` for
  command timeouts and `Windows.swift` for revalidation before focus.
- For YouTube Music changes, trace messages from `Browser/YouTubeMusic` through
  `scripts/youtube-music-host` to `YouTubeBridge.swift`. Check payload changes
  against `YouTubeMusic.swift` and `Tests/orbitaTests/YouTubeMusicTests.swift`.
- Update [the guide](docs/guide.md) when changing controls or configuration.

## Validation

- On macOS 15+ with Xcode 26.3 (CI), run `make check` for lint, tests and a signed
  release build. Use `make format` to fix Swift formatting.
- For focused tests, use `./scripts/test --filter workspaceClick` to run the
  workspace click tests. The wrapper handles standalone Command Line Tools.
- For UI changes, use `swift run` to preview below the notch. Check the changed
  interaction against the guide and report any steps you could not exercise.
- For live YouTube Music checks, follow the guide's Chrome setup. The installer
  writes to the user's Application Support directory.
