import Foundation
import Observation
import Testing

@testable import orbita

private func date(_ iso: String) throws -> Date {
  try #require(ISO8601DateFormatter().date(from: iso))
}

@Test func clockMonthBrowsingAndLiveRollover() throws {
  let cal = ClockComparison.calendar(in: .gmt)
  let last = try date("2023-12-31T23:59:00Z")
  let next = last.addingTimeInterval(60)
  var clock = ClockComparison()
  #expect(clock.month(at: next, in: cal) == next)
  clock.move(1, at: last, in: cal)
  #expect(clock.month(at: last, in: cal) == next)
  clock.move(1, at: last, in: cal)
  #expect(clock.instant(at: last) == last)
  clock.select(30, at: last, in: cal)
  #expect(clock.anchor == nil)
  clock.select(29, at: last, in: cal)
  let leap = try date("2024-02-29T23:59:00Z")
  #expect(clock.instant(at: next) == leap)
  clock.move(-2, at: next, in: cal)
  #expect(cal.component(.month, from: clock.month(at: next, in: cal)) == 12)
  let sixWeeks = Month(try date("2026-08-01T00:00:00Z"), zone: .gmt)
  #expect(sixWeeks.days.count == 37)
}

@Test func clockScrubUsesOneInstantAcrossZonesAndResets() throws {
  var clock = ClockComparison()
  let now = try date("2026-01-01T00:00:00Z")
  #expect(clock.zones == ["Asia/Tokyo", "America/Sao_Paulo"])
  #expect(Month.time(now, in: clock.zones[1]).hasSuffix("21:00"))
  clock.scrub(1, at: now)
  let instant = clock.instant(at: now.addingTimeInterval(500))
  #expect(instant == now.addingTimeInterval(900))
  clock.zones[1] = "Asia/Kathmandu"
  #expect(Month.time(instant, in: clock.zones[0]).hasSuffix("09:15"))
  #expect(Month.time(instant, in: clock.zones[1]).hasSuffix("06:00"))
  for i in -50...50 {
    clock.scrub(i, at: instant)
    #expect(
      clock.instant(at: instant) == now.addingTimeInterval(Double(max(-48, min(i, 48)) * 900)))
  }
  clock.reset()
  #expect(clock.anchor == nil && clock.browsing == nil && clock.steps == 0)
  #expect(clock.instant(at: instant) == instant)
  #expect(clock.zones[1] == "Asia/Kathmandu")
}

@Test func clockScrubCrossesDSTAndHandlesMissingLocalTime() throws {
  let zone = try #require(TimeZone(identifier: "America/New_York"))
  let cal = ClockComparison.calendar(in: zone)
  var clock = ClockComparison()
  let spring = try date("2026-03-08T06:45:00Z")
  clock.scrub(1, at: spring)
  #expect(Month.clock(clock.instant(at: spring), zone: zone) == "03:00")
  clock.reset()
  let previous = try date("2026-03-07T07:30:00Z")
  clock.select(8, at: previous, in: cal)
  #expect(Month.clock(clock.instant(at: previous), zone: zone) == "03:30")
  clock.reset()
  let fall = try date("2026-11-01T05:45:00Z")
  clock.scrub(1, at: fall)
  #expect(Month.clock(clock.instant(at: fall), zone: zone) == "01:00")
}

@Test func clockZeroOffsetStaysPausedUntilNow() throws {
  let start = try date("2026-03-07T07:30:00Z")
  let later = start.addingTimeInterval(120)
  var clock = ClockComparison()
  clock.scrub(4, at: start)
  clock.scrub(0, at: later)
  #expect(clock.anchor == start)
  #expect(clock.instant(at: later) == start)
  clock.reset()
  #expect(clock.instant(at: later) == later)
  clock.select(7, at: start, in: ClockComparison.calendar(in: .gmt))
  #expect(clock.anchor == start)
  #expect(clock.instant(at: later) == start)
}

@Test @MainActor func clockScrubPausesAtZeroAndIgnoresRepeatedTicks() {
  let now = Date()
  for step in [0, 5, -48, 48] {
    let session = ClockSession()
    session.scrub(step, at: now)
    #expect(session.comparison.anchor == now)
    withObservationTracking {
      _ = session.comparison.steps
    } onChange: {
      Issue.record("Repeated scrub unnecessarily invalidated the clock")
    }
    session.scrub(step, at: now.addingTimeInterval(1))
    if abs(step) == 48 { session.scrub(step * 2, at: now) }
  }
}

@Test func curitibaUsesSaoPauloRulesWithoutReplacingEitherDefault() throws {
  var clock = ClockComparison()
  #expect(clock.zones == ["Asia/Tokyo", "America/Sao_Paulo"])
  let city = try #require(ClockComparison.choices.first { $0 == "Curitiba" })
  clock.zones[0] = city
  #expect(ClockComparison.name(city) == "Curitiba")
  #expect(ClockComparison.timeZone(city)?.identifier == "America/Sao_Paulo")
  for iso in ["2018-12-25T02:30:00Z", "2026-12-25T02:30:00Z"] {
    let instant = try date(iso)
    #expect(Month.time(instant, in: city) == Month.time(instant, in: clock.zones[1]))
  }
}

@Test func clockSelectionIncludesTheLocalWeekdayAcrossSixRows() throws {
  let month = Month(try date("2026-08-01T00:00:00Z"), zone: .gmt)
  #expect(month.selectionLabel(nil) == month.title)
  #expect(month.selectionLabel(1).hasPrefix(tr("Saturday, 1", "sábado, 1")))
  #expect(month.selectionLabel(30).hasPrefix(tr("Sunday, 30", "domingo, 30")))
}
