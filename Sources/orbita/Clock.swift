import SwiftUI

struct Month {
  let days: [Int?]
  let today: Int
  private let date: Date
  private let style: Date.FormatStyle
  var fullDate: String { date.formatted(style.weekday(.wide).day().month(.wide).year()) }
  let title: String
  let weekdays: [String]
  init(_ date: Date, zone: TimeZone = .current) {
    let calendar = ClockComparison.calendar(in: zone)
    weekdays = calendar.weekdaySymbols
    today = calendar.component(.day, from: date)
    let start = calendar.dateInterval(of: .month, for: date)?.start ?? date
    let blanks = calendar.component(.weekday, from: start) - 1
    days =
      Array(repeating: nil, count: blanks)
      + (calendar.range(of: .day, in: .month, for: date) ?? 1..<1).map(Optional.some)
    self.date = date
    style = Date.FormatStyle(locale: appLocale, calendar: calendar, timeZone: zone)
    title = date.formatted(style.month(.wide).year())
  }
  func selectionLabel(_ day: Int?) -> String {
    guard let day, let index = days.firstIndex(of: day) else { return title }
    return "\(weekdays[index % 7]), \(day) \(title)"
  }

  static func clock(_ date: Date, zone: TimeZone = .current, seconds: Bool = false) -> String {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone
    let parts = calendar.dateComponents([.hour, .minute, .second], from: date)
    let time = String(format: "%02d:%02d", parts.hour!, parts.minute!)
    return seconds ? time + String(format: ":%02d", parts.second!) : time
  }

  static func time(_ date: Date, in id: String) -> String {
    guard let zone = ClockComparison.timeZone(id) else { return "—" }
    let day = date.formatted(
      Date.FormatStyle(locale: appLocale, timeZone: zone).weekday(.abbreviated))
    return day + " " + clock(date, zone: zone)
  }
}

// Draw the small fixed calendar and landscape captions directly in the canvas.
// Core Text uses a bottom-up baseline; the callers specify a top-down midline.
extension CGContext {
  fileprivate func label(
    _ string: String, _ font: NSFont, _ color: CGColor,
    x: CGFloat, y: CGFloat, width: CGFloat? = nil
  ) {
    func line(_ value: String) -> CTLine {
      CTLineCreateWithAttributedString(
        NSAttributedString(
          string: value,
          attributes: [
            .font: font, .foregroundColor: NSColor(cgColor: color) ?? .white,
          ]))
    }
    let text = line(string)
    let length = CTLineGetTypographicBounds(text, nil, nil, nil)
    let left = width == nil ? x - length / 2 : x
    textPosition = CGPoint(x: left, y: -y - (font.ascender + font.descender) / 2)
    if let width, length > width,
      let short = CTLineCreateTruncatedLine(text, width, .end, line("…"))
    {
      CTLineDraw(short, self)
    } else {
      CTLineDraw(text, self)
    }
  }
}

private struct ClockControl: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.opacity(configuration.isPressed ? 0.65 : 1)
  }
}

struct ClockMenu: View {
  @Environment(\.barColors) private var palette
  let pinned: Bool
  let session: ClockSession
  private var comparison: ClockComparison { session.comparison }
  @State private var choosing: Int?

  var body: some View {
    if pinned {
      TimelineView(.everyMinute) { tick in
        let now = tick.date
        HStack(spacing: 16) {
          month(at: now).frame(width: 196)
          if let choosing {
            picker(choosing)
          } else {
            comparisonPanel(at: now)
          }
        }.frame(maxWidth: 752).frame(height: 158)
          .lineLimit(1).monospacedDigit().buttonStyle(ClockControl())
      }
    } else {
      TimelineView(.periodic(from: .now, by: 1)) { tick in
        HStack {
          Text(Month(tick.date).fullDate).bold()
          Spacer()
          Text(Month.clock(tick.date, seconds: true)).monospacedDigit().foregroundStyle(
            palette.accent)
        }.lineLimit(1)
      }
    }
  }

  private func month(at now: Date) -> some View {
    let cal = ClockComparison.calendar()
    let first = comparison.month(at: now, in: cal)
    let month = Month(first)
    func day(_ date: Date) -> Int? {
      cal.isDate(date, equalTo: first, toGranularity: .month)
        ? cal.component(.day, from: date) : nil
    }
    let today = day(now)
    let selected = day(comparison.anchor ?? now)
    return MonthGrid(month: month, today: today, selected: selected) { day in
      session.comparison.select(day, at: .now, in: cal)
    } move: { delta in
      session.comparison.move(delta, at: now, in: cal)
    }
  }

  private func comparisonPanel(at now: Date) -> some View {
    let instant = comparison.instant(at: now)
    let local = Month.clock(instant)
    let day = instant.formatted(Date.FormatStyle(locale: appLocale).day().month(.twoDigits))
    let live = comparison.anchor == nil && comparison.browsing == nil
    let paused = comparison.anchor != nil
    let localDate = "Local  \(local) · \(day)"
    let reset = tr("Now", "Agora")
    let delta = offset
    return VStack(spacing: 6) {
      HStack(spacing: 8) {
        scene(0, at: instant)
        scene(1, at: instant)
      }.frame(height: 88)
      HStack(spacing: 6) {
        Canvas { context, size in
          let ink = palette.foreground.resolve(in: context.environment).cgColor
          let accent = palette.accent.resolve(in: context.environment).cgColor
          context.withCGContext { cg in
            cg.scaleBy(x: 1, y: -1)
            cg.label(
              (paused ? "Ⅱ  " : "") + localDate,
              .monospacedDigitSystemFont(ofSize: 12, weight: .semibold),
              ink, x: 0, y: 11, width: max(1, size.width - 50))
            cg.label(
              delta, .monospacedDigitSystemFont(ofSize: 12, weight: .regular), accent,
              x: size.width - 24, y: 11)
          }
        }.accessibilityElement().accessibilityLabel(
          (paused ? tr("Time paused, ", "Horário pausado, ") : "") + localDate)
        control(reset, action: { session.comparison.reset() }) { context, size in
          let ink = palette.foreground.resolve(in: context.environment).cgColor
          let button = CGRect(origin: .zero, size: size)
          context.fill(
            Path(roundedRect: button, cornerRadius: 11), with: .color(palette.overlay.opacity(0.13))
          )
          context.withCGContext { cg in
            cg.scaleBy(x: 1, y: -1)
            cg.label(
              reset, .systemFont(ofSize: 12, weight: .semibold), ink, x: button.midX, y: button.midY
            )
          }
        }.frame(width: 56).disabled(live).opacity(live ? 0.55 : 1)
      }.frame(height: 22)
      ruler
    }
  }

  private func control(
    _ name: String, value: String = "", action: @escaping () -> Void,
    draw: @escaping (inout GraphicsContext, CGSize) -> Void
  ) -> some View {
    Button(action: action) {
      Canvas(renderer: draw).contentShape(Rectangle())
    }.accessibilityLabel(name).accessibilityValue(value)
  }

  private func scene(_ i: Int, at date: Date) -> some View {
    let id = comparison.zones[i]
    let zone = ClockComparison.timeZone(id) ?? .gmt
    let city = ClockComparison.name(id)
    let hour = ClockComparison.calendar(in: zone).component(.hour, from: date)
    let time = Month.clock(date, zone: zone)
    let day = date.formatted(
      Date.FormatStyle(locale: appLocale, timeZone: zone)
        .weekday(.abbreviated).day().month(.abbreviated))
    let selectZone = { choosing = i }
    return control(
      tr("Time zone ", "Fuso horário ") + String(i + 1),
      value: "\(city), \(time), \(day)", action: selectZone
    ) { context, size in
      context.clip(to: Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 10))
      WorldScene(zone: id, hour: hour).draw(in: context, size: size)
      context.withCGContext { cg in
        cg.scaleBy(x: 1, y: -1)
        let width = max(1, size.width - 18)
        let white = CGColor.white
        cg.label(
          city + " ▾", .systemFont(ofSize: 12, weight: .semibold), white,
          x: 9, y: 20, width: width)
        cg.label(
          time, .monospacedDigitSystemFont(ofSize: 24, weight: .semibold), white,
          x: 9, y: 44, width: width)
        cg.label(day, .systemFont(ofSize: 11), white, x: 9, y: 70, width: width)
      }
    }
  }

  private var offset: String {
    let steps = comparison.steps
    return (steps < 0 ? "−" : "+") + String(format: "%d:%02d", abs(steps) / 4, abs(steps) % 4 * 15)
  }

  private var ruler: some View {
    GeometryReader { frame in
      let width = max(1, frame.size.width - 12)
      let x = CGFloat(comparison.steps + 48) * width / 96
      Canvas { context, _ in
        var ticks = Path()
        for i in 0...96 {
          let x = 6 + CGFloat(i) * width / 96
          let half: CGFloat = i % 24 == 0 ? 9 : i % 4 == 0 ? 6 : 3
          ticks.move(to: CGPoint(x: x, y: 12 - half))
          ticks.addLine(to: CGPoint(x: x, y: 12 + half))
        }
        context.stroke(ticks, with: .color(palette.foreground.opacity(0.55)), lineWidth: 1)
        let knob = CGRect(x: x + 3, y: 1, width: 6, height: 22)
        context.fill(Path(roundedRect: knob, cornerRadius: 3), with: .color(palette.accent))
      }.contentShape(Rectangle())
        .gesture(
          DragGesture(minimumDistance: 0).onChanged { event in
            session.scrub(Int(((event.location.x - 6) * 96 / width).rounded()) - 48, at: .now)
          })
    }.frame(height: 24).accessibilityElement()
      .accessibilityLabel(tr("Time offset", "Deslocamento de horário"))
      .accessibilityValue(offset)
      .accessibilityAdjustableAction { direction in
        session.scrub(comparison.steps + (direction == .increment ? 1 : -1), at: .now)
      }
  }

  private func picker(_ i: Int) -> some View {
    VStack(spacing: 4) {
      HStack {
        Text(tr("Time zone ", "Fuso horário ") + String(i + 1)).bold()
        Spacer()
        Button(tr("Cancel", "Cancelar")) { choosing = nil }.foregroundStyle(palette.accent)
      }.frame(height: 24)
      ScrollView {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 120))], spacing: 2) {
          ForEach(ClockComparison.choices, id: \.self) { id in
            Button {
              session.comparison.zones[i] = id
              choosing = nil
            } label: {
              Text(ClockComparison.name(id)).frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 5).frame(height: 24).contentShape(Rectangle())
                .background(
                  palette.accent.opacity(id == comparison.zones[i] ? 0.25 : 0), in: Capsule())
            }.help(id).accessibilityLabel(id)
              .accessibilityAddTraits(id == comparison.zones[i] ? .isSelected : [])
          }
        }
      }
    }.font(.system(size: 12))
  }
}

// Six fixed rows keep dates and month controls stationary while browsing.
private struct MonthGrid: View {
  @Environment(\.barColors) private var palette
  let month: Month
  let today: Int?
  let selected: Int?
  let select: (Int) -> Void
  let move: (Int) -> Void

  private var previous: String { tr("Previous month", "Mês anterior") }
  private var next: String { tr("Next month", "Próximo mês") }

  var body: some View {
    Canvas { context, _ in
      let ink = palette.foreground.resolve(in: context.environment).cgColor
      let accent = palette.accent.resolve(in: context.environment).cgColor
      let onAccent = palette.onAccent.resolve(in: context.environment).cgColor
      context.withCGContext { cg in
        cg.scaleBy(x: 1, y: -1)
        cg.label(month.title, .systemFont(ofSize: 13, weight: .bold), ink, x: 98, y: 12)
        let arrow = NSFont.systemFont(ofSize: 23, weight: .medium)
        cg.label("‹", arrow, ink, x: 13, y: 11)
        cg.label("›", arrow, ink, x: 183, y: 11)
        let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        for (index, weekday) in month.weekdays.enumerated() {
          cg.label(
            weekday.prefix(1).uppercased(with: appLocale), font, accent,
            x: CGFloat(index * 28 + 14), y: 33)
        }
        for (index, day) in month.days.enumerated() {
          guard let day else { continue }
          let x = CGFloat(index % 7 * 28 + 14)
          let y = CGFloat(index / 7 * 19) + 52.5
          if day == selected || day == today {
            let rect = CGRect(x: x - 12, y: -y - 9, width: 24, height: 18)
            cg.addPath(CGPath(roundedRect: rect, cornerWidth: 8, cornerHeight: 8, transform: nil))
            cg.setFillColor(accent)
            cg.setStrokeColor(accent)
            cg.drawPath(using: day == selected ? .fill : .stroke)
          }
          cg.label(String(day), font, day == selected ? onAccent : ink, x: x, y: y)
        }
      }
    }.frame(width: 196, height: 157).contentShape(Rectangle())
      .onTapGesture { point in
        if point.y < 24 {
          if point.x < 28 { move(-1) }
          if point.x >= 168 { move(1) }
          return
        }
        guard point.y >= 43, point.x >= 0, point.x < 196 else { return }
        let index = (Int((point.y - 24) / 19) - 1) * 7 + Int(point.x / 28)
        if month.days.indices.contains(index), let day = month.days[index] { select(day) }
      }
      .accessibilityElement()
      .accessibilityAction(named: Text(previous)) { move(-1) }
      .accessibilityAction(named: Text(next)) { move(1) }
      .accessibilityLabel(tr("Day of month", "Dia do mês"))
      .accessibilityValue(month.selectionLabel(selected))
      .accessibilityAdjustableAction { direction in
        let last = month.days.count - month.days.prefix(while: { $0 == nil }).count
        switch direction {
        case .increment: select(min(last, (selected ?? 0) + 1))
        case .decrement: select(max(1, (selected ?? (last + 1)) - 1))
        @unknown default: break
        }
      }
  }
}
