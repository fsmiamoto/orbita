import Foundation
import Observation

// The drawer survives a new hosting view when display geometry changes.
@MainActor @Observable final class ClockSession {
  var comparison = ClockComparison()

  func scrub(_ step: Int, at now: Date) {
    // Crossing into the same tick must not invalidate the whole panel.
    guard comparison.anchor == nil || comparison.steps != ClockComparison.clamp(step) else {
      return
    }
    comparison.scrub(step, at: now)
  }
}

// A nil anchor follows the clock. Once picked, the date and quarter-hour
// offsets describe one instant, not independent wall times in each city.
struct ClockComparison {
  private(set) var anchor: Date?
  private(set) var browsing: Date?
  private(set) var steps = 0
  var zones = ["Asia/Tokyo", "America/Sao_Paulo"]

  static func calendar(in zone: TimeZone = .current) -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.locale = appLocale
    calendar.timeZone = zone
    return calendar
  }

  func instant(at now: Date) -> Date {
    (anchor ?? now).addingTimeInterval(TimeInterval(steps * 900))
  }

  func month(at now: Date, in calendar: Calendar) -> Date {
    let date = browsing ?? anchor ?? now
    return calendar.dateInterval(of: .month, for: date)?.start ?? date
  }

  mutating func move(_ delta: Int, at now: Date, in calendar: Calendar) {
    browsing = calendar.date(byAdding: .month, value: delta, to: month(at: now, in: calendar))
  }

  mutating func select(_ day: Int, at now: Date, in calendar: Calendar) {
    let first = month(at: now, in: calendar)
    guard let range = calendar.range(of: .day, in: .month, for: first), range.contains(day),
      let date = calendar.date(bySetting: .day, value: day, of: first)
    else { return }
    let base = anchor ?? now
    let time = calendar.dateComponents([.hour, .minute, .second], from: base)
    anchor =
      calendar.isDate(date, inSameDayAs: base)
      ? base
      : calendar.nextDate(
        after: calendar.startOfDay(for: date).addingTimeInterval(-1), matching: time,
        matchingPolicy: .nextTimePreservingSmallerComponents, repeatedTimePolicy: .first)
  }

  static func clamp(_ step: Int) -> Int { min(48, max(-48, step)) }

  mutating func scrub(_ step: Int, at now: Date) {
    if anchor == nil { anchor = now }
    steps = Self.clamp(step)
  }

  mutating func reset() {
    anchor = nil
    browsing = nil
    steps = 0
  }

  // Curitiba shares São Paulo’s IANA rules, but has its own landscape.
  static let curitiba = "Curitiba"
  static func timeZone(_ city: String) -> TimeZone? {
    TimeZone(identifier: city == curitiba ? "America/Sao_Paulo" : city)
  }

  static func name(_ zone: String) -> String {
    switch zone {
    case "Asia/Tokyo": tr("Tokyo", "Tóquio")
    case "America/Sao_Paulo": "São Paulo"
    default:
      (zone.split(separator: "/").last.map(String.init) ?? zone)
        .replacingOccurrences(of: "_", with: " ")
    }
  }

  static let choices: [String] = {
    let common = [
      "Asia/Tokyo", "America/Sao_Paulo", curitiba, "UTC", "Europe/London", "America/New_York",
      "Asia/Kolkata",
    ]
    return common
      + TimeZone.knownTimeZoneIdentifiers.filter { !common.contains($0) }
      .sorted { name($0).localizedStandardCompare(name($1)) == .orderedAscending }
  }()
}
