import SwiftUI

enum Widget: String, CaseIterable {
  case devin = "Devin"
  case system = "Performance"
  case wifi = "Wi-Fi"
  case music = "Music"
  case sound = "Sound"
  case battery = "Battery"
  case clock = "Calendar"
  var title: String {
    switch self {
    case .system: tr(rawValue, "Desempenho")
    case .wifi, .devin: rawValue
    case .music: tr(rawValue, "Música")
    case .sound: tr(rawValue, "Som")
    case .battery: tr(rawValue, "Bateria")
    case .clock: tr(rawValue, "Calendário")
    }
  }
  var width: CGFloat {
    switch self {
    case .devin: 52
    case .system: 66
    case .wifi, .music, .sound: 35
    case .battery: 76
    case .clock: 62
    }
  }
  static let visible = allCases.filter {
    switch $0 {
    case .devin: Devin.enabled
    case .music: Music.binary != nil || BrowserFeed.youtubeMusic.installed
    default: true
    }
  }
  static let total = visible.reduce(CGFloat.zero) { $0 + $1.width }

  static func batterySymbol(level: Int, isCharging: Bool) -> String {
    if isCharging { return "battery.100percent.bolt" }
    return "battery.\(Int((Double(level) / 25).rounded()) * 25)percent"
  }
}

struct Trace: View {
  let history: [Int?]
  let color: Color
  var body: some View {
    Canvas { context, size in
      var line = Path()
      var connected = false
      for (index, sample) in history.enumerated() {
        guard let sample else {
          connected = false
          continue
        }
        let point = CGPoint(
          x: size.width * CGFloat(40 - history.count + index) / 39,
          y: 2 + (size.height - 4) * (1 - CGFloat(sample) / 100))
        if connected { line.addLine(to: point) } else { line.move(to: point) }
        connected = true
        if index == history.count - 1 {
          context.fill(
            Path(ellipseIn: CGRect(x: point.x - 2, y: point.y - 2, width: 4, height: 4)),
            with: .color(color))
        }
      }
      context.stroke(
        line, with: .color(color),
        style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
    }.overlay {
      if history.last.flatMap({ $0 }) == nil { Text("—").foregroundStyle(.secondary) }
    }
  }
}

struct Widgets: View {
  @Environment(\.barColors) private var palette
  @ObservedObject var data: Samples
  @ObservedObject var drawer: Drawer
  @ObservedObject var devin: Devin
  private var batteryDescription: String {
    [data.battery.map { "\($0)%" }, data.power].compactMap { $0 }.joined(separator: ", ")
  }
  var status: Color {
    switch data.severity {
    case .critical: palette.critical
    case .warning: palette.warning
    case .normal: palette.accent
    }
  }
  var body: some View {
    HStack(spacing: 0) {
      ForEach(Widget.visible, id: \.self) { item in
        Button {
          drawer.click(.widget(item))
        } label: {
          icon(item).frame(width: item.width, height: 30)
            .foregroundStyle(
              drawer.state.item == .widget(item) ? palette.accent : palette.foreground)
        }.accessibilityLabel(item.title)
          .accessibilityValue(Text(devin.summary), isEnabled: item == .devin)
          .accessibilityValue(Text(batteryDescription), isEnabled: item == .battery)
          .background(HoverSurface { drawer.hover(.widget(item), $0) })
      }
    }.buttonStyle(Touch()).font(.system(size: 16, weight: .medium))
  }
  @ViewBuilder func icon(_ item: Widget) -> some View {
    switch item {
    case .devin:
      HStack(spacing: 4) {
        BotGlyph().opacity(devin.snapshot == nil ? 0.45 : 1)
        if let count = devin.snapshot?.bots.count, count > 0 {
          Text(String(count)).font(.system(size: 11, weight: .bold, design: .rounded))
            .foregroundStyle(palette.onAccent).padding(.horizontal, 4)
            .frame(minWidth: 17, minHeight: 17).background(palette.accent, in: Capsule())
        }
      }
    case .system: Trace(history: data.history, color: status).frame(width: 52, height: 22)
    case .wifi:
      Image(systemName: data.wifi.map { $0 ? "wifi" : "wifi.slash" } ?? "wifi.exclamationmark")
    case .music:
      Image(systemName: "music.note")
    case .sound:
      if let level = data.volume {
        Image(
          systemName: data.muted == true || level == 0
            ? "speaker.slash.fill" : "speaker.wave.\(min(3, 1 + level / 34)).fill")
      } else {
        Image(systemName: "speaker.badge.exclamationmark")
      }
    case .battery:
      HStack(spacing: 4) {
        if let level = data.battery {
          Image(systemName: Widget.batterySymbol(level: level, isCharging: data.isCharging))
          Text("\(level)%").font(.system(size: 14, weight: .semibold, design: .rounded))
        } else {
          Text("—")
        }
      }
    case .clock:
      TimelineView(.periodic(from: .now, by: 1)) { tick in
        Text(Month.clock(tick.date))
          .lineLimit(1).minimumScaleFactor(0.8)
          .font(.system(size: 16, weight: .semibold, design: .rounded)).monospacedDigit()
      }
    }
  }
}
