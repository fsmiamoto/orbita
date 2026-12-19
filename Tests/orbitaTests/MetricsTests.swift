import CoreLocation
import Testing

@testable import orbita

@Test func chargeBucketsPreserveGapsAndBoundTheSession() {
  var history = ChargeHistory()
  history.record(nil, minute: 100)
  history.record(80, minute: 100)
  history.record(79, minute: 103)
  #expect(history.levels == [80, nil, nil, 79])
  history.record(nil, minute: 104)
  #expect(history.levels == [80, nil, nil, 79, nil])
  history.record(81, minute: 300)
  #expect(history.levels.count == 40)
  #expect(history.levels.compactMap { $0 } == [81])
  history.record(78, minute: 101)
  #expect(history.levels == [78])
}

@Test func processRankingIgnoresReusedPIDsAndResets() {
  func entry(_ ticks: UInt64, _ started: UInt64 = 1) -> ProcessLoad.Entry {
    .init(name: "task", started: started, ticks: ticks)
  }
  let old = ProcessLoad(
    time: 10, entries: Dictionary(uniqueKeysWithValues: (1...6).map { (Int32($0), entry(10)) }))
  let new = ProcessLoad(
    time: 110,
    entries: [
      1: entry(11), 2: entry(23), 3: entry(18), 4: entry(250),
      5: entry(900, 2), 6: entry(9), 7: entry(500),
    ])
  #expect(new.leaders(since: old).map(\.percent) == [240, 13, 8])
  #expect(old.leaders(since: new).isEmpty)
  #expect(old.leaders(since: old).isEmpty)
}

private func counters(_ time: Double, _ bytes: UInt64, index: UInt32 = 1) -> Traffic.Counters {
  .init(index: index, received: bytes, sent: bytes / 2, time: time)
}

@Test func interfaceRatesUseRealIntervalsAndBoundedHistory() {
  var traffic = Traffic()
  let base: UInt64 = 1 << 33
  traffic.record(counters(0, base))
  #expect(traffic.samples.isEmpty)
  traffic.record(counters(0.5, base + 1_000_000))
  #expect(traffic.samples.last?.download == 16 && traffic.samples.last?.upload == 8)
  traffic.record(counters(2.5, base + 3_000_000))
  #expect(traffic.samples.map(\.download) == [16, 8])
  #expect(traffic.samples.map(\.upload) == [8, 4])
  #expect(traffic.sample(at: 37) == nil)
  #expect(traffic.sample(at: 38)?.time == 0.5)
  #expect(traffic.sample(at: 39)?.time == 2.5)
  #expect(traffic.sample(at: 40) == nil)
  for i in 3...50 { traffic.record(counters(Double(i), base + 3_000_000)) }
  #expect(traffic.samples.count == 40)
  #expect(traffic.sample(at: 0)?.time == 11)
  #expect(traffic.samples.allSatisfy { $0.download == 0 && $0.upload == 0 })
}

@Test func interfaceChangeDisconnectSleepAndCounterResetInvalidateRates() {
  for invalid in [nil, counters(3, 0), counters(3, 30, index: 2), counters(8, 30), counters(2, 30)]
  {
    var traffic = Traffic()
    traffic.record(counters(1, 10))
    traffic.record(counters(2, 20))
    #expect(!traffic.samples.isEmpty)
    traffic.record(invalid)
    #expect(traffic.samples.isEmpty)
  }
}

@Test func wirelessTitleDistinguishesPowerAndPrivacy() {
  #expect(WirelessLink(ssid: "old").title(enabled: false, ip: "old") == tr("Off", "Desativado"))
  #expect(WirelessLink().title(enabled: nil, ip: nil) == tr("Unavailable", "Indisponível"))
  #expect(
    WirelessLink(ssid: "<redacted>").title(enabled: true, ip: nil)
      == tr("Unavailable", "Indisponível"))
  #expect(
    WirelessLink().title(enabled: true, ip: "local")
      == tr("Name unavailable", "Nome indisponível"))
  #expect(WirelessLink(ssid: "Test").title(enabled: true, ip: nil) == "Test")
}

@Test func wirelessNamePermissionOnlyForHiddenConnectedNetworks() {
  let hidden = WirelessLink(ssid: "<redacted>", signal: -44)
  #expect(hidden.nameAction(enabled: true, ip: nil, authorization: .notDetermined) == .request)
  #expect(hidden.nameAction(enabled: true, ip: nil, authorization: .denied) == .settings)
  #expect(hidden.nameAction(enabled: true, ip: nil, authorization: .authorizedAlways) == nil)
  #expect(hidden.nameAction(enabled: true, ip: nil, authorization: .restricted) == nil)
  #expect(hidden.nameAction(enabled: true, ip: nil, authorization: nil) == nil)
  #expect(hidden.nameAction(enabled: false, ip: nil, authorization: .notDetermined) == nil)
  #expect(WirelessLink().nameAction(enabled: true, ip: nil, authorization: .notDetermined) == nil)
  #expect(
    WirelessLink(ssid: "").nameAction(enabled: true, ip: "local", authorization: .notDetermined)
      == .request)
  #expect(
    WirelessLink(ssid: "Home").nameAction(enabled: true, ip: "local", authorization: .notDetermined)
      == nil)
}

@Test func batteryHealthUsesSystemInformationAndSkipsAmbiguousReadings() {
  func condition(_ health: String, cycles: Int) -> BatteryCondition {
    BatteryCondition.parse(
      """
      {"SPPowerDataType": [
        {"_name": "spac_charger_information"},
        {"_name": "spbattery_information", "sppower_battery_health_info": {
          "sppower_battery_health": "\(health)", "sppower_battery_cycle_count": \(cycles)
        }}
      ]}
      """)
  }
  let good = condition("Good", cycles: 68)
  #expect(good.healthLabel == tr("Good", "Boa"))
  #expect(good.cycles == 68)
  let unknown = condition("Check Battery", cycles: 0)
  #expect(unknown.healthLabel == nil)
  #expect(unknown.cycles == 0)
  #expect(condition("Unknown", cycles: -1).cycles == nil)
  #expect(condition("Unknown", cycles: -1).healthLabel == nil)
  #expect(condition("Service Recommended", cycles: 1).healthLabel != nil)
  #expect(BatteryCondition.parse("{}").healthLabel == nil)
  #expect(BatteryCondition.parse("invalid").cycles == nil)
}
