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
  #expect(traffic.downloads.isEmpty && traffic.upload == nil)
  traffic.record(counters(0.5, base + 1_000_000))
  #expect(traffic.downloads == [16] && traffic.upload == 8)
  traffic.record(counters(2.5, base + 3_000_000))
  #expect(traffic.trace == [100, 50])
  for i in 3...50 { traffic.record(counters(Double(i), base + 3_000_000)) }
  #expect(traffic.upload == 0)
  #expect(traffic.trace == Array(repeating: 0, count: 40))
}

@Test func interfaceChangeDisconnectSleepAndCounterResetInvalidateRates() {
  for invalid in [nil, counters(3, 0), counters(3, 30, index: 2), counters(8, 30), counters(2, 30)]
  {
    var traffic = Traffic()
    traffic.record(counters(1, 10))
    traffic.record(counters(2, 20))
    #expect(!traffic.trace.isEmpty)
    traffic.record(invalid)
    #expect(traffic.trace.isEmpty && traffic.upload == nil)
  }
}

@Test func wirelessTitleDistinguishesPowerAndPrivacy() {
  #expect(WirelessLink.title(enabled: false, network: "old", ip: "old") == tr("Off", "Desativado"))
  #expect(
    WirelessLink.title(enabled: nil, network: nil, ip: nil) == tr("Unavailable", "Indisponível"))
  #expect(
    WirelessLink.title(enabled: true, network: "<redacted>", ip: nil)
      == tr("Unavailable", "Indisponível"))
  #expect(
    WirelessLink.title(enabled: true, network: nil, ip: "local")
      == tr("Name unavailable", "Nome indisponível"))
  #expect(WirelessLink.title(enabled: true, network: "Test", ip: nil) == "Test")
}
