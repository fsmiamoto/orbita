import Synchronization
import Testing

@testable import orbita

private let speakers = AudioOutput(id: 1, uid: "one", name: "Speakers")
private let phones = AudioOutput(id: 2, uid: "two", name: "Headphones")

private func snapshot(_ output: AudioOutput) -> AudioSnapshot {
  AudioSnapshot(
    device: output.id, output: output.name, adjustable: true,
    volume: output == speakers ? 75 : 23, muted: false, uid: output.uid)
}

private final class FakeAudio: AudioRouting {
  struct State {
    var routes = AudioRoutes(input: "Mic", outputs: [speakers, phones])
    var actual = snapshot(speakers)
    var writes: [UInt32] = []
    var accepted = true
    var readback: AudioSnapshot?
  }
  let state = Mutex(State())
  func current() -> AudioSnapshot { state.withLock { $0.actual } }
  func routes() -> AudioRoutes { state.withLock { $0.routes } }
  func setDefault(_ id: UInt32) -> Bool {
    state.withLock {
      $0.writes.append(id)
      if let next = $0.readback { $0.actual = next }
      return $0.accepted
    }
  }
  var writes: [UInt32] { state.withLock { $0.writes } }
}

@Test @MainActor func explicitOutputAndConfirmedVolume() async {
  let hardware = FakeAudio()
  let samples = Samples(routing: hardware) { _ in Issue.record("Unexpected volume write") }
  let poll = samples.request
  samples.recordAudio(hardware.current(), revision: poll)
  let routes = await samples.audioRoutes()
  #expect(routes.outputs == [speakers, phones] && routes.input == "Mic")
  #expect(await samples.selectOutput(speakers) == false)
  #expect(hardware.writes.isEmpty)
  hardware.state.withLock { $0.readback = snapshot(phones) }
  #expect(await samples.selectOutput(phones))
  samples.recordAudio(snapshot(speakers), revision: poll)
  samples.setVolume(100, for: speakers.id, uid: speakers.uid)
  #expect(hardware.writes == [phones.id])
  #expect(samples.isCurrent(phones) && samples.volume == 23)
}

@Test @MainActor func staleOutputTargetsAreNotWritten() async {
  let hardware = FakeAudio()
  let samples = Samples(routing: hardware)
  samples.recordAudio(hardware.current(), revision: samples.request)
  hardware.state.withLock { $0.routes = AudioRoutes() }
  let unavailable = await samples.audioRoutes()
  #expect(unavailable.input == nil && unavailable.outputs.isEmpty)
  #expect(await samples.selectOutput(phones) == false)
  hardware.state.withLock {
    $0.routes.outputs = [AudioOutput(id: phones.id, uid: "replacement", name: phones.name)]
  }
  #expect(await samples.selectOutput(phones) == false)
  hardware.state.withLock {
    $0.routes.outputs = [phones]
    $0.actual = AudioSnapshot()
  }
  #expect(await samples.selectOutput(phones) == false)
  #expect(hardware.writes.isEmpty)
  #expect(samples.output == nil && samples.volume == nil)
}

@Test @MainActor func outputRequiresHardwareReadback() async {
  let hardware = FakeAudio()
  let samples = Samples(routing: hardware)
  samples.recordAudio(hardware.current(), revision: samples.request)
  #expect(await samples.selectOutput(phones) == false)  // Accepted but unchanged.
  #expect(samples.isCurrent(speakers) && samples.volume == 75)
  hardware.state.withLock {
    $0.accepted = false
    $0.readback = AudioSnapshot()
  }
  #expect(await samples.selectOutput(phones) == false)
  #expect(samples.device == nil && samples.volume == nil && !samples.switchingOutput)
  #expect(hardware.writes == [phones.id, phones.id])
}
