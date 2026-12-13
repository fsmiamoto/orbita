import Testing

@testable import orbita

@Test func batterySymbolShowsActiveCharging() {
  #expect(Widget.batterySymbol(level: 22, isCharging: true) == "battery.100percent.bolt")
  #expect(Widget.batterySymbol(level: 22, isCharging: false) == "battery.25percent")
  #expect(Widget.batterySymbol(level: 100, isCharging: false) == "battery.100percent")
}

@Test func loadThresholds() {
  var monitor = LoadMonitor()
  #expect(monitor.update(cpu: 79, gpu: 79, pressure: false, at: 0) == .normal)
  #expect(monitor.update(cpu: 80, gpu: nil, pressure: false, at: 1) == .warning)
  #expect(monitor.update(cpu: 79, gpu: nil, pressure: false, at: 2) == .normal)
  for second in 3..<23 {
    let level = monitor.update(cpu: nil, gpu: 80, pressure: false, at: Double(second))
    #expect(level == .warning)
  }
  #expect(monitor.update(cpu: nil, gpu: 80, pressure: false, at: 23) == .critical)
  #expect(monitor.update(cpu: nil, gpu: nil, pressure: false, at: 24) == .normal)
  #expect(monitor.update(cpu: nil, gpu: nil, pressure: true, at: 25) == .critical)
  #expect(monitor.update(cpu: 99, gpu: nil, pressure: false, at: 26) == .warning)
  #expect(monitor.update(cpu: 99, gpu: nil, pressure: false, at: 60) == .warning)
}

@Test @MainActor func unavailableSamplesLeaveGaps() {
  let samples = Samples { _ in Issue.record("Unexpected volume write") }
  #expect(samples.network == nil && samples.wifi == nil && samples.ip == nil)
  #expect(samples.battery == nil && samples.power == nil)
  #expect(!samples.isCharging)
  #expect(samples.output == nil && samples.volume == nil && samples.muted == nil)
  for second in 0..<40 {
    samples.record(cpu: second, gpu: 85, ram: 50, pressure: false, at: Double(second))
  }
  #expect(samples.severity == .critical)
  samples.record(cpu: nil, gpu: nil, ram: nil, pressure: false, at: 40)
  #expect(samples.cpu == nil && samples.gpu == nil && samples.ram == nil)
  #expect(samples.severity == .normal)
  let expected: [Int?] = (1..<40).map { Optional($0) } + [nil]
  #expect(samples.history == expected)
}

@Test @MainActor func volumeRequiresExplicitIntent() {
  var writes: [Int] = []
  let samples = Samples { writes.append($0) }
  samples.record(cpu: 90, gpu: 0, ram: 75, pressure: false, at: 0)
  #expect(writes.isEmpty)
  samples.setVolume(95, for: 77, uid: "A")  // Device disappeared before release.
  #expect(writes.isEmpty)
  samples.recordAudio(AudioSnapshot(device: 1, adjustable: true, uid: "A"), revision: 0)
  samples.setVolume(42, for: 1, uid: "A")
  samples.setVolume(-1, for: 1, uid: "A")
  samples.setVolume(101, for: 1, uid: "A")
  #expect(writes == [42, 0, 100])
  #expect(samples.volume == nil)  // Only hardware readback confirms the level.
}

@Test @MainActor func routeChangeDuringVolumeWrite() {
  var writes: [Int] = []
  let samples = Samples { writes.append($0) }
  let first = AudioSnapshot(
    device: 1, output: "A", adjustable: true, volume: 80, muted: false, uid: "A")
  let second = AudioSnapshot(
    device: 2, output: "B", adjustable: true, volume: 15, muted: true, uid: "B")
  samples.recordAudio(first, revision: samples.request)
  let pendingPoll = samples.request
  samples.setVolume(50, for: 1, uid: "A")
  samples.recordAudio(second, revision: pendingPoll)
  #expect(samples.device == 2 && samples.output == "B" && samples.muted == true)
  #expect(samples.volume == nil)
  samples.setVolume(75, for: 1, uid: "A")
  #expect(writes == [50])
  samples.recordAudio(second, revision: samples.request)
  #expect(samples.volume == 15)
}

@Test @MainActor func missingOrReusedVolumeIdentity() {
  var writes: [Int] = []
  let samples = Samples { writes.append($0) }
  for uid in [nil, "", "new"] {
    samples.recordAudio(AudioSnapshot(device: 1, adjustable: true, uid: uid), revision: 0)
    samples.setVolume(10, for: 1, uid: "old")
    samples.setVolume(10, for: 1, uid: "")
  }
  #expect(writes.isEmpty)
  samples.setVolume(10, for: 1, uid: "new")
  #expect(writes == [10])
}

@Test @MainActor func cpuHistoryBreaksAfterPause() {
  let samples = Samples()
  for time in [1.0, 2, 10] {
    samples.record(cpu: 15, gpu: nil, ram: nil, pressure: false, at: time)
  }
  #expect(samples.history == [15, 15, nil, 15])
}
