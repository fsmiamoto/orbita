import Foundation
import Testing

@testable import orbita

@Test func colorConfig() throws {
  let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
  defer { try? FileManager.default.removeItem(at: directory) }
  let file = directory.appendingPathComponent("config.toml")
  let defaults = OrbitaConfig(directory: directory)
  #expect(defaults.appearance == nil)
  #expect(defaults.colors.accent == nil)
  #expect(defaults.colors.background == nil)
  #expect(defaults.colors.foreground == nil)
  try """
  [colors]
  accent = "#05aBcD" # mixed case
  background = '#f6f4ff'
  foreground = "#000000"
  [symbols]
  accent = "star"
  """.write(to: file, atomically: true, encoding: .utf8)
  let config = OrbitaConfig(directory: directory)
  #expect(config.colors.accent == 0x05ABCD)
  #expect(config.colors.background == 0xF6F4FF)
  #expect(config.colors.foreground == 0)
  #expect(config.symbols["accent"] == "star")

  for invalid in ["abc123", "#abc", "#12345678", "#+12345", "#12345g", " #123456"] {
    try """
    accent = "#123456"
    [colors]
    accent = '\(invalid)'
    background = "#FFFFFF"
    foreground = '\(invalid)'
    """.write(to: file, atomically: true, encoding: .utf8)
    let partial = OrbitaConfig(directory: directory)
    #expect(partial.colors.accent == nil)
    #expect(partial.colors.background == 0xFFFFFF)
    #expect(partial.colors.foreground == nil)
  }

  try """
  background = "#FFFFFF"
  [colors]
  background = "#fff"
  foreground = "#112233"
  accent = "#9689FF"
  """.write(to: file, atomically: true, encoding: .utf8)
  let partial = OrbitaConfig(directory: directory)
  #expect(partial.colors.background == nil)
  #expect(partial.colors.foreground == 0x112233)
  #expect(partial.colors.accent == 0x9689FF)
}

@Test func appearanceConfig() throws {
  let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
  defer { try? FileManager.default.removeItem(at: directory) }
  let file = directory.appendingPathComponent("config.toml")
  for mode in ["auto", "light", "dark", "unknown"] {
    try """
    appearance = "light"
    [colors]
    appearance = "\(mode)"
    accent = "#9689FF"
    [colors.dark]
    background = "#10014E"
    accent = "#bad"
    [ colors . light ] # daylight
    appearance = "dark"
    foreground = '#000000'
    accent = "#5930bf"
    [colors.other]
    background = "#FFFFFF"
    """.write(to: file, atomically: true, encoding: .utf8)
    let config = OrbitaConfig(directory: directory)
    #expect(config.appearance?.rawValue == (mode == "unknown" ? nil : mode))
    #expect(config.colors.accent == 0x9689FF)
    #expect(config.colors.background == nil)
    #expect(config.darkColors.background == 0x10014E)
    #expect(config.darkColors.accent == nil)
    #expect(config.lightColors.foreground == 0)
    #expect(config.lightColors.accent == 0x5930BF)
    #expect(config.lightColors.background == nil)
  }
}

@Test @MainActor func workspaceConfig() throws {
  let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
  defer { try? FileManager.default.removeItem(at: directory) }
  let file = directory.appendingPathComponent("config.toml")
  #expect(OrbitaConfig(directory: directory).svgs.isEmpty)
  try """
  language = "pt-BR"
  reduce_motion = true
  [svgs] # relative to this file
  "Dev #1" = 'test #1.svg' # a real file
  Bots = "/absolute/bot.svg"
  Remote = "https://example.invalid/icon.svg"
  broken = "unclosed
  [other]
  Ignore = "file.svg"
  [symbols]
  2 = "globe"
  'Dev #1' = 'terminal.fill'
  """.write(to: file, atomically: true, encoding: .utf8)
  let icon = directory.appendingPathComponent("test #1.svg")
  try "<svg viewBox='0 0 10 10'><path d='M0 0H10V10Z'/></svg>".write(
    to: icon, atomically: true, encoding: .utf8)
  let config = OrbitaConfig(directory: directory)
  #expect(config.language == "pt-BR" && config.reduceMotion)
  #expect(config.svgs == ["Dev #1": icon.path, "Bots": "/absolute/bot.svg"])
  #expect(config.symbols == ["Dev #1": "terminal.fill", "2": "globe"])
  #expect(LocalSVG.load(config.svgs)["Dev #1"] != nil)
  let override = OrbitaConfig(
    directory: directory,
    environment: [
      "ORBITA_LANGUAGE": "en-US", "ORBITA_REDUCE_MOTION": "0",
      "ORBITA_SVGS": "{}", "ORBITA_SYMBOLS": #"{"3":"star"}"#,
    ])
  #expect(override.language == "en-US" && !override.reduceMotion)
  #expect(override.svgs.isEmpty && override.symbols == ["3": "star"])
}

// GNU Stow with --no-folding links every file, so config.toml and its artwork are both symlinks.
@Test @MainActor func stowLinkedArtwork() throws {
  let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  let package = root.appendingPathComponent("dotfiles")
  let directory = root.appendingPathComponent("config")
  for folder in [package, directory] {
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  }
  defer { try? FileManager.default.removeItem(at: root) }
  try """
  [svgs]
  Linked = "icon.svg"
  Absolute = "\(directory.path)/icon.svg"
  DoubleSlash = "/\(package.path)/icon.svg"
  MissingParent = "\(package.path)/missing/../icon.svg"
  EmbeddedNul = "icon.svg\0ignored"
  Dangling = "gone.svg"
  Folder = "folder.svg"
  """.write(to: package.appendingPathComponent("config.toml"), atomically: true, encoding: .utf8)
  try "<svg viewBox='0 0 10 10'><path d='M0 0H10V10Z'/></svg>".write(
    to: package.appendingPathComponent("icon.svg"), atomically: true, encoding: .utf8)
  let links = [
    "config.toml": package.appendingPathComponent("config.toml"),
    "icon.svg": package.appendingPathComponent("icon.svg"),
    "gone.svg": package.appendingPathComponent("gone.svg"), "folder.svg": package,
  ]
  for (name, target) in links {
    try FileManager.default.createSymbolicLink(
      at: directory.appendingPathComponent(name), withDestinationURL: target)
  }
  let images = LocalSVG.load(OrbitaConfig(directory: directory).svgs)
  #expect(images.keys.sorted() == ["Absolute", "Linked"])
  let override = OrbitaConfig(
    directory: directory, environment: ["ORBITA_SVGS": #"{"Linked":"\#(directory.path)/icon.svg"}"#]
  )
  #expect(override.svgs["Linked"] == directory.appendingPathComponent("icon.svg").path)
  #expect(LocalSVG.load(override.svgs).isEmpty)
}

@Test func widgetConfig() throws {
  let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
  defer { try? FileManager.default.removeItem(at: directory) }
  let file = directory.appendingPathComponent("config.toml")
  let defaults = OrbitaConfig(directory: directory)
  #expect(defaults.devinEnabled && defaults.bluetoothEnabled)
  for (settings, enabled) in [
    ("[widgets]\ndevin = false # keep music", false),
    ("[widgets]\ndevin = true", true),
    ("[widgets]\ndevin = 'false'", true),
    ("[colors]\ndevin = false", true),
    ("[widgets]\ndevin = false\n[symbols]\ndevin = 'star'", false),
  ] {
    try settings.write(to: file, atomically: true, encoding: .utf8)
    let config = OrbitaConfig(directory: directory)
    #expect(config.devinEnabled == enabled && config.bluetoothEnabled)
    try settings.replacingOccurrences(of: "devin", with: "bluetooth").write(
      to: file, atomically: true, encoding: .utf8)
    let other = OrbitaConfig(directory: directory)
    #expect(other.bluetoothEnabled == enabled && other.devinEnabled)
  }
}

@Test func autoHideConfigOverridesStartupFlagOnlyWhenExplicit() throws {
  let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
  defer { try? FileManager.default.removeItem(at: directory) }
  let file = directory.appendingPathComponent("config.toml")
  for (settings, expected, expectedWithFlag) in [
    ("", false, true),
    ("auto_hide = false # always visible", false, false),
    ("auto_hide = true", true, true),
    ("auto_hide = 'false'", false, true),
    ("[widgets]\nauto_hide = false", false, true),
  ] {
    try settings.write(to: file, atomically: true, encoding: .utf8)
    let config = OrbitaConfig(directory: directory)
    #expect(config.autoHide(arguments: []) == expected)
    #expect(config.autoHide(arguments: ["--auto-hide"]) == expectedWithFlag)
  }
}
