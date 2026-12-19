import SwiftUI

extension BarColors {
  fileprivate func meter(_ severity: Severity) -> Color {
    switch severity {
    case .critical: critical
    case .warning: warning
    case .normal: accent
    }
  }
}

struct DotsSlot: View {
  @Environment(\.barColors) private var palette
  @ObservedObject var data: Samples
  let drawer: Drawer

  var body: some View {
    let levels = Pulse.columns(data.history)
    let severity = data.severity
    let color = palette.meter(severity)
    Button {
      drawer.click(.widget(.system))
    } label: {
      Canvas { context, _ in
        var bright = Path()
        var dim = Path()
        for (column, level) in levels.enumerated() {
          guard let level else { continue }
          for row in 0..<5 {
            let dot = CGRect(
              x: 0.15 + 3.5 * CGFloat(column), y: 3.15 + 3.5 * CGFloat(4 - row),
              width: 2.7, height: 2.7)
            if row < level { bright.addEllipse(in: dot) } else { dim.addEllipse(in: dot) }
          }
        }
        context.fill(dim, with: .color(color.opacity(0.26)))
        context.fill(bright, with: .color(color))
        // GPU load and memory pressure can be critical even with a flat CPU.
        if severity != .normal {
          let alert = CGRect(x: 4, y: 21, width: 16, height: 2)
          context.fill(Path(roundedRect: alert, cornerRadius: 1), with: .color(color))
        }
      }.frame(width: 24, height: 23)
        .overlay {
          if levels.allSatisfy({ $0 == nil }) { Text("—").foregroundStyle(color) }
        }
        .frame(width: Widget.system.width, height: 30)
    }.accessibilityLabel(Widget.system.title)
      .accessibilityValue(Pulse.value(cpu: data.cpu, severity: data.severity))
  }
}

struct PulseHistory: View {
  @Environment(\.barColors) private var palette
  @ObservedObject var data: Samples
  @State private var column: Int?

  private func percent(_ value: Int?) -> String { value.map { "\($0)%" } ?? "—" }

  private var reading: String {
    guard let column else { return tr("CPU · Now", "CPU · Agora") }
    let index = column + data.history.count - 40
    guard let age = Pulse.age(data.historyTimes, at: index) else {
      return tr("No sample", "Sem amostra")
    }
    let time = age == 0 ? tr("Now", "Agora") : "−\(age)s"
    return "\(time) · CPU \(percent(data.history[index]))"
  }

  var body: some View {
    let color = palette.meter(data.severity)
    VStack(spacing: 11) {
      HStack(spacing: 8) {
        metric("CPU", data.cpu, color)
        Spacer(minLength: 0)
        metric("GPU", data.gpu, palette.foreground)
        Spacer(minLength: 0)
        metric("RAM", data.ram, palette.foreground)
      }
      bars(color)
      Text(reading).font(.system(size: 12)).foregroundStyle(palette.foreground.opacity(0.85))
    }
  }

  private func metric(_ name: String, _ value: Int?, _ color: Color) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(name).font(.system(size: 11, weight: .semibold))
      Text(percent(value)).font(.system(size: 21, weight: .semibold, design: .rounded))
    }.foregroundStyle(color).accessibilityElement(children: .combine)
  }

  private func bars(_ color: Color) -> some View {
    let history = data.history
    return GeometryReader { frame in
      let step = max(1, frame.size.width / 40)
      let inspect: (CGFloat) -> Void = { x in
        column = max(0, min(39, Int(x / step)))
      }
      Canvas { context, size in
        var bars = Path()
        for (index, cpu) in history.enumerated() {
          guard let cpu else { continue }
          let x = CGFloat(40 - history.count + index) * step
          let height = max(2, size.height * CGFloat(cpu) / 100)
          bars.addRoundedRect(
            in: CGRect(
              x: x + 1, y: size.height - height,
              width: step - 2, height: height), cornerSize: CGSize(width: 2, height: 2))
        }
        context.fill(bars, with: .color(color))
        if let column {
          let mark = CGRect(x: CGFloat(column) * step, y: 0, width: step, height: size.height)
          context.stroke(Path(mark), with: .color(palette.foreground), lineWidth: 1)
        }
      }.contentShape(Rectangle())
        .onContinuousHover { phase in
          switch phase {
          case .active(let point): inspect(point.x)
          case .ended: column = nil
          }
        }
        .gesture(DragGesture(minimumDistance: 0).onChanged { inspect($0.location.x) })
    }.frame(height: 58).accessibilityElement()
      .accessibilityLabel(tr("CPU history", "Histórico de CPU"))
      .accessibilityValue(column == nil ? percent(data.cpu) : reading)
      .accessibilityAdjustableAction { direction in
        column = min(39, max(0, (column ?? 39) + (direction == .increment ? 1 : -1)))
      }
  }
}
