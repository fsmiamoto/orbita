import SwiftUI

private enum BarColorsKey: EnvironmentKey {
  static let defaultValue = BarColors()
}

extension EnvironmentValues {
  var barColors: BarColors {
    get { self[BarColorsKey.self] }
    set { self[BarColorsKey.self] = newValue }
  }
}

struct BarTheme: ViewModifier {
  let config: OrbitaConfig
  @Environment(\.colorScheme) private var systemScheme

  func body(content: Content) -> some View {
    // Read macOS appearance above the bar's own color scheme override.
    let palette = BarColors(config: config, system: systemScheme)
    content
      .environment(\.barColors, palette)
      .environment(\.colorScheme, palette.scheme)
  }
}

extension Color.Resolved {
  fileprivate init(rgb: UInt32) {
    self.init(
      red: Float((rgb >> 16) & 0xff) / 255, green: Float((rgb >> 8) & 0xff) / 255,
      blue: Float(rgb & 0xff) / 255)
  }

  // Compare the contrast ratios of black and white against this color.
  fileprivate var prefersDarkText: Bool {
    let luminance = 0.2126 * linearRed + 0.7152 * linearGreen + 0.0722 * linearBlue
    return (luminance + 0.05) / 0.05 > 1.05 / (luminance + 0.05)
  }
}

struct BarColors {
  let scheme: ColorScheme
  let background: Color
  let foreground: Color
  let accent: Color
  let onAccent: Color

  var overlay: Color { scheme == .light ? .black : .white }
  var graph: Color {
    scheme == .light
      ? Color(red: 0, green: 0.4, blue: 0.32) : Color(red: 0.55, green: 0.87, blue: 0.75)
  }
  var warning: Color { scheme == .light ? Color(red: 0.57, green: 0.36, blue: 0) : .yellow }
  var critical: Color { scheme == .light ? Color(red: 0.76, green: 0.14, blue: 0.13) : .red }

  init(config: OrbitaConfig, system: ColorScheme) {
    let useLight: Bool
    switch config.appearance {
    case .auto: useLight = system == .light
    case .light: useLight = true
    case .dark, nil: useLight = false
    }
    let overrides = useLight ? config.lightColors : config.darkColors
    self.init(
      background: overrides.background ?? config.colors.background ?? (useLight ? 0xF6F4FF : nil),
      foreground: overrides.foreground ?? config.colors.foreground,
      accent: overrides.accent ?? config.colors.accent)
  }

  init(background: UInt32? = nil, foreground: UInt32? = nil, accent: UInt32? = nil) {
    let surface = background.map(Color.Resolved.init(rgb:))
    let light = surface?.prefersDarkText ?? false
    scheme = light ? .light : .dark
    self.background = surface.map(Color.init) ?? .black
    let ink = Color(red: 0.086, green: 0.063, blue: 0.129)
    let ivory = Color(red: 0.965, green: 0.957, blue: 1)
    self.foreground = foreground.map { Color(.init(rgb: $0)) } ?? (light ? ink : ivory)

    if let accent {
      let resolved = Color.Resolved(rgb: accent)
      self.accent = Color(resolved)
      onAccent = resolved.prefersDarkText ? .black : .white
    } else {
      self.accent =
        light
        ? Color(red: 0.35, green: 0.19, blue: 0.75) : Color(red: 0.776, green: 0.706, blue: 1)
      onAccent = light ? .white : ink
    }
  }
}
