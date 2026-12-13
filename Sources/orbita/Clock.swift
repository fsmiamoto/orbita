import SwiftUI

struct Month {
  let days: [Int?]
  let today: Int
  let fullDate: String
  let title: String
  let weekdays: [String]
  init(_ date: Date, zone: TimeZone = .current) {
    var calendar = Calendar(identifier: .gregorian)
    calendar.locale = appLocale
    calendar.timeZone = zone
    weekdays = calendar.weekdaySymbols
    today = calendar.component(.day, from: date)
    let start = calendar.dateInterval(of: .month, for: date)?.start ?? date
    let blanks = calendar.component(.weekday, from: start) - 1
    days =
      Array(repeating: nil, count: blanks)
      + (calendar.range(of: .day, in: .month, for: date) ?? 1..<1).map(Optional.some)
    let style = Date.FormatStyle(locale: appLocale, calendar: calendar, timeZone: zone)
    title = date.formatted(style.month(.wide).year())
    fullDate = date.formatted(style.weekday(.wide).day().month(.wide).year())
  }
  static func clock(_ date: Date, zone: TimeZone = .current, seconds: Bool = false) -> String {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone
    let parts = calendar.dateComponents([.hour, .minute, .second], from: date)
    let time = String(format: "%02d:%02d", parts.hour!, parts.minute!)
    return seconds ? time + String(format: ":%02d", parts.second!) : time
  }

  static func time(_ date: Date, in id: String) -> String {
    guard let zone = TimeZone(identifier: id) else { return "—" }
    let day = date.formatted(
      Date.FormatStyle(locale: appLocale, timeZone: zone).weekday(.abbreviated))
    return day + " " + clock(date, zone: zone)
  }
}

struct ClockMenu: View {
  @Environment(\.barColors) private var palette
  let pinned: Bool
  var body: some View {
    TimelineView(.periodic(from: .now, by: 1)) { tick in
      content(at: tick.date)
    }
  }
  func content(at date: Date) -> some View {
    let time = Month.clock(date, seconds: true)
    return HStack(spacing: 28) {
      if pinned {
        calendar(Month(date))
        Divider().frame(height: 116)
        VStack(alignment: .leading, spacing: 14) {
          city(tr("Local time", "Hora local"), time)
          city(tr("Tokyo", "Tóquio"), Month.time(date, in: "Asia/Tokyo"))
          city("São Paulo", Month.time(date, in: "America/Sao_Paulo"))
        }
      } else {
        Text(Month(date).fullDate).bold()
        Spacer()
        Text(time).foregroundStyle(palette.accent)
      }
    }.monospacedDigit().lineLimit(1)
  }
  func city(_ name: String, _ time: String) -> some View {
    HStack {
      Text(name).foregroundStyle(palette.foreground.opacity(0.75))
      Spacer()
      Text(time).bold()
    }
  }
  func calendar(_ month: Month) -> some View {
    VStack(spacing: 3) {
      Text(month.title).bold()
      Grid(horizontalSpacing: 9, verticalSpacing: 0) {
        GridRow {
          ForEach(0..<7) { index in
            Text(month.weekdays[index].prefix(1).uppercased(with: appLocale))
              .foregroundStyle(palette.accent).accessibilityLabel(month.weekdays[index])
          }
        }
        ForEach(0..<((month.days.count + 6) / 7), id: \.self) { week in
          GridRow {
            ForEach(0..<7) { column in
              let i = week * 7 + column
              let day = i < month.days.count ? month.days[i] : nil
              Text(day.map(String.init) ?? "").frame(width: 22, height: 19)
                .foregroundStyle(day == month.today ? palette.onAccent : palette.foreground)
                .background(day == month.today ? palette.accent : .clear, in: Capsule())
            }
          }
        }
      }.font(.system(size: 12, weight: .medium, design: .rounded))
    }.fixedSize()
  }
}
