import SwiftUI
import Testing

@testable import orbita

@Test func defaultAccentPreservesLavenderAndInk() {
  let palette = BarColors()
  #expect(palette.accent == Color(red: 0.776, green: 0.706, blue: 1))
  #expect(palette.onAccent == Color(red: 0.086, green: 0.063, blue: 0.129))
}

@Test func customAccentUsesSRGBAndContrastingForeground() {
  let palette = BarColors(accent: 0xFF8000)
  let resolved = palette.accent.resolve(in: EnvironmentValues())
  #expect(resolved.red == 1)
  #expect(abs(resolved.green - 128.0 / 255) < 0.001)
  #expect(resolved.blue == 0)
  #expect(palette.onAccent == .black)
  #expect(BarColors(accent: 0x0000FF).onAccent == .white)
  #expect(BarColors(accent: 0x00FF00).onAccent == .black)
  #expect(BarColors(accent: 0x000000).onAccent == .white)
}

@Test func darkBarKeepsExistingDefaults() {
  let colors = BarColors()
  #expect(colors.background == .black)
  #expect(colors.scheme == .dark)
  #expect(colors.foreground == Color(red: 0.965, green: 0.957, blue: 1))
  #expect(colors.overlay == .white)
  #expect(colors.graph == Color(red: 0.55, green: 0.87, blue: 0.75))
  #expect(colors.warning == .yellow)
  #expect(colors.critical == .red)
  #expect(BarColors(background: 0x10014E).scheme == .dark)
}

@Test func lightBarUsesContrastingDefaults() {
  let colors = BarColors(background: 0xF6F4FF)
  #expect(colors.scheme == .light)
  #expect(colors.overlay == .black)
  #expect(colors.onAccent == .white)
  func luminance(_ color: Color) -> Float {
    let rgb = color.resolve(in: EnvironmentValues())
    return 0.2126 * rgb.linearRed + 0.7152 * rgb.linearGreen + 0.0722 * rgb.linearBlue
  }
  let background = luminance(colors.background)
  for color in [colors.foreground, colors.accent, colors.graph, colors.warning, colors.critical] {
    #expect((background + 0.05) / (luminance(color) + 0.05) > 4.5)
  }
}

@Test func explicitColorsArePreservedRegardlessOfBackground() {
  for background: UInt32 in [0x000000, 0xFFFFFF] {
    let colors = BarColors(background: background, foreground: 0xFF0000, accent: 0x0000FF)
    let env = EnvironmentValues()
    #expect(colors.background.resolve(in: env).red == (background == 0 ? 0 : 1))
    #expect(colors.foreground.resolve(in: env) == Color.Resolved(red: 1, green: 0, blue: 0))
    #expect(colors.accent.resolve(in: env) == Color.Resolved(red: 0, green: 0, blue: 1))
    #expect(colors.onAccent == .white)
  }
}

private func themeConfig(_ text: String) throws -> OrbitaConfig {
  let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
  defer { try? FileManager.default.removeItem(at: directory) }
  try text.write(
    to: directory.appendingPathComponent("config.toml"), atomically: true, encoding: .utf8)
  return OrbitaConfig(directory: directory)
}

@Test func automaticAppearanceFollowsSystemAndMergesEachColor() throws {
  let config = try themeConfig(
    """
    [colors]
    appearance = "auto"
    accent = "#9689FF"
    [colors.dark]
    background = "#10014E"
    [colors.light]
    accent = "#5930BF"
    foreground = "#161021"
    """)
  let dark = BarColors(config: config, system: .dark)
  let light = BarColors(config: config, system: .light)
  #expect(dark.scheme == .dark)
  #expect(dark.background == BarColors(background: 0x10014E).background)
  #expect(dark.accent == BarColors(accent: 0x9689FF).accent)
  #expect(light.scheme == .light)
  #expect(light.background == BarColors(background: 0xF6F4FF).background)
  #expect(light.accent == BarColors(accent: 0x5930BF).accent)
  #expect(light.foreground == BarColors(foreground: 0x161021).foreground)
  #expect(light.onAccent == .white)
  #expect(dark.onAccent == .black)
}

@Test func fixedAndLegacyAppearancesIgnoreSystemChanges() throws {
  let light = try themeConfig("[colors]\nappearance = 'light'")
  let dark = try themeConfig("[colors]\nappearance = 'dark'")
  let original = try themeConfig("[colors]\naccent = '#9689FF'")
  let pale = try themeConfig("[colors]\nbackground = '#FFFFFF'")
  for system in [ColorScheme.dark, .light] {
    #expect(BarColors(config: light, system: system).scheme == .light)
    #expect(BarColors(config: dark, system: system).scheme == .dark)
    #expect(BarColors(config: original, system: system).background == .black)
    #expect(BarColors(config: pale, system: system).scheme == .light)
  }
}
