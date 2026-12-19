import Foundation
import Testing

@testable import orbita

@Test func pulsePadsOnTheLeftAndKeepsTheLatestSevenInOrder() {
  #expect(Pulse.columns([]) == [nil, nil, nil, nil, nil, nil, nil])
  #expect(Pulse.columns([0, nil, 21]) == [nil, nil, nil, nil, 0, nil, 2])
  #expect(Pulse.columns([99, 1, 20, 21, nil, 60, 80, 81]) == [1, 1, 2, nil, 3, 4, 5])
}

@Test func pulseRoundsUpAndClampsColumns() {
  #expect(Pulse.columns([-1, 0, 40, 41, 61, 100, Int.max]) == [0, 0, 2, 3, 4, 5, 5])
}

@Test func pulseDescribesCPUAndIndependentLoadSeverity() {
  #expect(Pulse.value(cpu: 0, severity: .normal) == "CPU 0%")
  #expect(Pulse.value(cpu: 12, severity: .warning) == tr("CPU 12%, warning", "CPU 12%, alerta"))
  #expect(Pulse.value(cpu: nil, severity: .normal) == tr("CPU unavailable", "CPU indisponível"))
  #expect(
    Pulse.value(cpu: nil, severity: .critical)
      == tr("CPU unavailable, critical", "CPU indisponível, crítico"))
}

@Test @MainActor func pulseTimesDistinguishUnavailableCPUFromPauses() {
  let samples = Samples()
  samples.record(cpu: 10, gpu: nil, ram: nil, pressure: false, at: 1)
  samples.record(cpu: nil, gpu: nil, ram: nil, pressure: false, at: 3.5)
  samples.record(cpu: 20, gpu: nil, ram: nil, pressure: false, at: 10)
  #expect(samples.history == [10, nil, nil, 20])
  #expect(samples.historyTimes == [1, 3.5, nil, 10])
  #expect(Pulse.age(samples.historyTimes, at: 0) == 9)
  #expect(Pulse.age(samples.historyTimes, at: 1) == 7)
  #expect(Pulse.age(samples.historyTimes, at: 2) == nil)
  #expect(Pulse.age(samples.historyTimes, at: 3) == 0)
}

@Test @MainActor func pulseTimesRollWithHistoryAcrossAGap() {
  let samples = Samples()
  for second in 0..<40 {
    samples.record(cpu: second, gpu: nil, ram: nil, pressure: false, at: Double(second))
  }
  samples.record(cpu: nil, gpu: nil, ram: nil, pressure: false, at: 50)
  let values: [Int?] = (2..<40).map { $0 } + [nil, nil]
  let times: [TimeInterval?] = (2..<40).map { Double($0) } + [nil, 50]
  #expect(samples.history == values)
  #expect(samples.historyTimes == times)
  #expect(Pulse.age(samples.historyTimes, at: 0) == 48)
}

@Test func pulseAgeUsesTheLatestTimestampAndRejectsMissingIndices() {
  let times: [TimeInterval?] = [2, 5.1, nil]
  #expect(Pulse.age(times, at: 0) == 3)
  #expect(Pulse.age(times, at: -1) == nil)
  #expect(Pulse.age(times, at: times.count) == nil)
  #expect(Pulse.age([], at: 0) == nil)
}

@Test @MainActor func pulseKeepsIndependentAlertsWhenAllColumnsAreMissing() {
  #expect(Widget.system.width == 35)
  let samples = Samples()
  for i in 0..<7 {
    samples.record(cpu: nil, gpu: 85, ram: nil, pressure: false, at: Double(i))
  }
  #expect(Pulse.columns(samples.history).allSatisfy { $0 == nil })
  #expect(samples.severity == .warning)
  #expect(
    Pulse.value(cpu: samples.cpu, severity: samples.severity)
      == tr("CPU unavailable, warning", "CPU indisponível, alerta"))
  samples.record(cpu: nil, gpu: nil, ram: nil, pressure: true, at: 7)
  #expect(samples.severity == .critical)
}

@Test @MainActor func pulseSeparatesPreSleepReadingsFromFreshLoad() {
  let samples = Samples()
  for time in [0.0, 1, 3602] {
    samples.record(cpu: 92, gpu: nil, ram: nil, pressure: false, at: time)
  }
  #expect(samples.history == [92, 92, nil, 92])
  #expect(Pulse.age(samples.historyTimes, at: 1) == 3601)
  #expect(samples.severity == .warning)
}

@Test @MainActor func pulseZeroCPUStillReportsGPUAndPressureAlerts() {
  let samples = Samples()
  for second in 0..<7 {
    samples.record(cpu: 0, gpu: 85, ram: nil, pressure: false, at: Double(second))
  }
  #expect(samples.severity == .warning)
  samples.record(cpu: 0, gpu: 0, ram: nil, pressure: true, at: 7)
  #expect(Pulse.columns(samples.history) == [0, 0, 0, 0, 0, 0, 0])
  #expect(samples.severity == .critical)
  #expect(
    Pulse.value(cpu: 0, severity: samples.severity) == tr("CPU 0%, critical", "CPU 0%, crítico"))
}
