import SwiftUI
import Testing

@testable import orbita

@Test func defaultAccentPreservesLavenderAndInk() {
  let accent = Accent(rgb: nil)
  #expect(accent.color == Color(red: 0.776, green: 0.706, blue: 1))
  #expect(accent.foreground == Color(red: 0.086, green: 0.063, blue: 0.129))
}

@Test func customAccentUsesSRGBAndContrastingForeground() {
  let accent = Accent(rgb: 0xFF8000)
  let resolved = accent.color.resolve(in: EnvironmentValues())
  #expect(resolved.red == 1)
  #expect(abs(resolved.green - 128.0 / 255) < 0.001)
  #expect(resolved.blue == 0)
  #expect(accent.foreground == .black)
  #expect(Accent(rgb: 0x0000FF).foreground == .white)
  #expect(Accent(rgb: 0x00FF00).foreground == .black)
  #expect(Accent(rgb: 0x000000).foreground == .white)
}
