import Foundation
import Testing

@testable import orbita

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
