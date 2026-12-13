import Foundation
import Testing

@testable import orbita

@Test func languageSelection() {
  for setting in [nil, "", "en-US", "fr-FR", "pt-PT", "pt"] {
    #expect(AppLanguage(setting) == .english)
  }
  #expect(AppLanguage("pt-BR") == .portuguese)
  #expect(AppLanguage(" PT_br ") == .portuguese)
}

@Test func localizedDisplay() {
  let portuguese =
    AppLanguage(ProcessInfo.processInfo.environment["ORBITA_LANGUAGE"]) == .portuguese
  #expect(tr("Hello", "Olá") == (portuguese ? "Olá" : "Hello"))
  #expect(Widget.clock.title == (portuguese ? "Calendário" : "Calendar"))
  #expect(oneDecimal(0.1) == (portuguese ? "0,1" : "0.1"))
  #expect(BatteryCondition(health: "Good").healthLabel == (portuguese ? "Boa" : "Good"))
  #expect(BatteryCondition().healthLabel == nil)
  let epoch = Date(timeIntervalSince1970: 0)
  let month = Month(epoch, zone: .gmt)
  #expect(month.title == (portuguese ? "janeiro de 1970" : "January 1970"))
  #expect(month.weekdays.first == (portuguese ? "domingo" : "Sunday"))
  let time = Month.time(epoch, in: "America/Sao_Paulo")
  #expect(time.hasSuffix(" 21:00"))
  #expect(Month.clock(epoch, zone: .gmt, seconds: true) == "00:00:00")
  #expect(Month.clock(epoch.addingTimeInterval(34380), zone: .gmt) == "09:33")
  #expect(Month.clock(epoch.addingTimeInterval(77580), zone: .gmt) == "21:33")
}

@Test func gregorianPreviewMatchesDetail() throws {
  let date = try #require(ISO8601DateFormatter().date(from: "2026-12-11T16:00:00Z"))
  let tokyo = Month(date, zone: try #require(TimeZone(identifier: "Asia/Tokyo")))
  let pt = AppLanguage(ProcessInfo.processInfo.environment["ORBITA_LANGUAGE"]) == .portuguese
  #expect(tokyo.fullDate == (pt ? "sábado, 12 de dezembro de 2026" : "Saturday, December 12, 2026"))
  #expect(tokyo.today == 12)
  #expect(tokyo.title == (pt ? "dezembro de 2026" : "December 2026"))
  #expect(Month(date, zone: .gmt).today == 11)
}
