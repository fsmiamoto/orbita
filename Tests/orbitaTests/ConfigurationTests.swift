import Foundation
import Testing

@testable import orbita

@Test func accentConfig() throws {
  let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
  defer { try? FileManager.default.removeItem(at: directory) }
  let file = directory.appendingPathComponent("config.toml")
  #expect(OrbitaConfig(directory: directory).accent == nil)
  try """
  [colors]
  accent = "#05aBcD" # mixed case
  [symbols]
  accent = "star"
  """.write(to: file, atomically: true, encoding: .utf8)
  let config = OrbitaConfig(directory: directory)
  #expect(config.accent == 0x05ABCD)
  #expect(config.symbols["accent"] == "star")

  for invalid in ["abc123", "#abc", "#12345678", "#+12345", "#12345g", " #123456"] {
    try """
    accent = "#123456"
    [colors]
    accent = '\(invalid)'
    """.write(to: file, atomically: true, encoding: .utf8)
    #expect(OrbitaConfig(directory: directory).accent == nil)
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
    directory: directory, environment: ["ORBITA_SVGS": #"{"Linked":"\#(directory.path)/icon.svg"}"#])
  #expect(override.svgs["Linked"] == directory.appendingPathComponent("icon.svg").path)
  #expect(LocalSVG.load(override.svgs).isEmpty)
}
