import SwiftUI

enum Widget: String, CaseIterable {
  case devin = "Devin"
  case system = "Performance"
  case wifi = "Wi-Fi"
  case bluetooth = "Bluetooth"
  case music = "Music"
  case sound = "Sound"
  case battery = "Battery"
  case clock = "Calendar"
  var title: String {
    switch self {
    case .system: tr(rawValue, "Desempenho")
    case .wifi, .bluetooth, .devin: rawValue
    case .music: tr(rawValue, "Música")
    case .sound: tr(rawValue, "Som")
    case .battery: tr(rawValue, "Bateria")
    case .clock: tr(rawValue, "Calendário")
    }
  }
  var width: CGFloat {
    switch self {
    case .devin: 52
    case .system, .wifi, .bluetooth, .music, .sound: 35
    case .battery: 76
    case .clock: 62
    }
  }
  static let visible = allCases.filter {
    switch $0 {
    case .devin: Devin.enabled
    case .bluetooth: OrbitaConfig.current.bluetoothEnabled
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
  @ObservedObject var data: Samples
  let drawer: Drawer
  let devin: Devin
  let music: Music

  var body: some View {
    // Only the meter needs to redraw when a new CPU sample arrives.
    WidgetRow(data: data, drawer: drawer, devin: devin, music: music,
      battery: data.battery, isCharging: data.isCharging, power: data.power,
      wifi: data.wifi, volume: data.volume, muted: data.muted)
  }
}

private struct WidgetRow: View {
  @Environment(\.barColors) private var palette
  let data: Samples
  let drawer: Drawer
  @ObservedObject var devin: Devin
  let music: Music
  let battery: Int?
  let isCharging: Bool
  let power: String?
  let wifi: Bool?
  let volume: Int?
  let muted: Bool?
  private var batteryDescription: String {
    [battery.map { "\($0)%" }, power].compactMap { $0 }.joined(separator: ", ")
  }
  var body: some View {
    HStack(spacing: 0) {
      ForEach(Widget.visible, id: \.self) { item in
        slot(item)
          .modifier(SlotTint(item: item, drawer: drawer))
          .buttonStyle(Touch { drawer.hover(.widget(item), $0) })
      }
    }.font(.system(size: 16, weight: .medium))
  }

  @ViewBuilder private func slot(_ item: Widget) -> some View {
    if item == .system {
      DotsSlot(data: data, drawer: drawer)
    } else if item == .music {
      MusicSlot(music: music, drawer: drawer)
    } else {
      Button {
        drawer.click(.widget(item))
      } label: {
        icon(item).frame(width: item.width, height: 30)
      }.accessibilityLabel(item.title)
        .accessibilityValue(Text(devin.summary), isEnabled: item == .devin)
        .accessibilityValue(Text(batteryDescription), isEnabled: item == .battery)
    }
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
    case .wifi:
      Image(systemName: wifi.map { $0 ? "wifi" : "wifi.slash" } ?? "wifi.exclamationmark")
    case .bluetooth: BluetoothGlyph()
    case .system, .music: EmptyView()
    case .sound:
      if let level = volume {
        Image(
          systemName: muted == true || level == 0
            ? "speaker.slash.fill" : "speaker.wave.\(min(3, 1 + level / 34)).fill")
      } else {
        Image(systemName: "speaker.badge.exclamationmark")
      }
    case .battery:
      HStack(spacing: 4) {
        if let level = battery {
          Image(systemName: Widget.batterySymbol(level: level, isCharging: isCharging))
          Text("\(level)%").font(.system(size: 14, weight: .semibold, design: .rounded))
        } else {
          Text("—")
        }
      }
    case .clock:
      TimelineView(.everyMinute) { tick in
        Text(Month.clock(tick.date))
        .lineLimit(1).minimumScaleFactor(0.8)
        .font(.system(size: 16, weight: .semibold, design: .rounded)).monospacedDigit()
      }
    }
  }
}

private struct SlotTint: ViewModifier {
  @Environment(\.barColors) private var palette
  let item: Widget
  @ObservedObject var drawer: Drawer

  func body(content: Content) -> some View {
    content.foregroundStyle(drawer.state.item == .widget(item) ? palette.accent : palette.foreground)
  }
}
