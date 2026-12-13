import Foundation
import Testing

@testable import orbita

private let pixel =
  "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="

private func event(_ payload: String, diff: Bool = false) -> Data {
  let line = #"{"type":"data","diff":\#(diff),"payload":\#(payload)}"#
  return Data((line + "\n").utf8)
}

@Test func musicFeedBuffersSplitUTF8AndReadsBatches() throws {
  var feed = MusicFeed()
  var states: [MusicState] = []
  let song = event(
    #"{"title":"Águas de Março","artist":"Elis","album":"Elis & Tom","playing":true}"#)
  let split = try #require(song.firstIndex(of: 0xC3)) + 1
  feed.consume(song.prefix(split)) { states.append($0.state) }
  #expect(states.isEmpty)
  let update = event(#"{"artist":null,"playing":false}"#, diff: true)
  feed.consume(song.dropFirst(split) + update + event("{}")) { states.append($0.state) }
  #expect(
    states == [
      .track(
        MusicTrack(title: "Águas de Março", artist: "Elis", album: "Elis & Tom", isPlaying: true)),
      .track(
        MusicTrack(title: "Águas de Março", artist: nil, album: "Elis & Tom", isPlaying: false)),
      .idle,
    ])
}

@Test func musicFeedUsesPlaybackRateWhenPlayingIsAbsent() {
  var feed = MusicFeed()
  var states: [MusicState] = []
  let song = event(#"{"title":"Radio"}"#)
  let play = event(#"{"playbackRate":1.5}"#, diff: true)
  let pause = event(#"{"playbackRate":0}"#, diff: true)
  feed.consume(song + play + pause) { states.append($0.state) }
  #expect(
    states == [
      .track(MusicTrack(title: "Radio", artist: nil, album: nil, isPlaying: nil)),
      .track(MusicTrack(title: "Radio", artist: nil, album: nil, isPlaying: true)),
      .track(MusicTrack(title: "Radio", artist: nil, album: nil, isPlaying: false)),
    ])
}

@Test func musicFeedMergesLateArtworkAndClearsItOnNullOrReplacement() {
  var feed = MusicFeed()
  var covers: [Bool] = []
  let song = event(#"{"title":"A","playing":true}"#)
  let cover = event(#"{"artworkData":"\#(pixel)"}"#, diff: true)
  let pause = event(#"{"playing":false}"#, diff: true)
  let remove = event(#"{"artworkData":null}"#, diff: true)
  let next = event(#"{"title":"B"}"#)
  for message in [song, cover, pause, remove, cover, next] {
    feed.consume(message) { covers.append($0.artwork != nil) }
  }
  #expect(covers == [false, true, true, false, true, false])
}

@Test func musicFeedResumesAfterOversizedAndInvalidEvents() {
  var feed = MusicFeed()
  var states: [MusicState] = []
  feed.consume(Data(repeating: 32, count: 8_388_609)) { states.append($0.state) }
  feed.consume(Data("\nbroken\n".utf8) + event("{}")) { states.append($0.state) }
  #expect(states == [.unavailable, .idle])
}

@Test func musicFeedIgnoresUnrelatedUpdates() {
  var feed = MusicFeed()
  feed.consume(event(#"{"title":"Track","playing":true}"#)) { _ in }
  feed.consume(event(#"{"shuffleMode":1,"repeatMode":1}"#, diff: true)) { _ in
    Issue.record("Unrelated changes should not redraw the widget")
  }
}

@Test @MainActor func musicControlsUseCurrentSnapshot() async {
  let music = Music { action in action != .previous }
  await music.send(.previous)
  #expect(!music.commandFailed)
  let track = MusicTrack(title: "Track", artist: nil, album: nil, isPlaying: true)
  music.receive(MusicSnapshot(state: .track(track)))
  await music.send(.previous)
  #expect(music.commandFailed && !music.sending)
  await music.send(.togglePlayPause)
  #expect(!music.commandFailed && !music.sending)
  #expect(music.snapshot.state == .track(track))
  music.receive(MusicSnapshot())
  #expect(music.snapshot.state == .idle)
}

@Test func musicFeedDeliversShortEventsBeforeThePipeCloses() throws {
  let pipe = Pipe()
  let received = DispatchSemaphore(value: 0)
  DispatchQueue.global().async {
    MusicFeed.listen(to: pipe.fileHandleForReading) { snapshot in
      if snapshot.state == .idle { received.signal() }
    }
  }
  defer { try? pipe.fileHandleForWriting.close() }
  try pipe.fileHandleForWriting.write(contentsOf: event("{}"))
  #expect(received.wait(timeout: .now() + 1) == .success)
}

@Test func musicProgressTracksSpeedPauseAndTrackChanges() throws {
  var feed = MusicFeed()
  var snapshot = MusicSnapshot()
  let song = event(
    #"{"title":"A","playing":true,"playbackRate":2,"durationMicros":100000000,"elapsedTimeMicros":30000000,"timestampEpochMicros":10000000}"#
  )
  feed.consume(song) { snapshot = $0 }
  let timeline = try #require(snapshot.timeline)
  #expect(timeline.fraction(at: Date(timeIntervalSince1970: 20)) == 0.5)
  #expect(timeline.fraction(at: Date(timeIntervalSince1970: 200)) == 1)
  feed.consume(event(#"{"playing":false,"elapsedTimeMicros":50000000}"#, diff: true)) {
    snapshot = $0
  }
  #expect(snapshot.timeline?.fraction(at: Date(timeIntervalSince1970: 200)) == 0.5)
  feed.consume(event(#"{"title":"Live","durationMicros":0}"#)) { snapshot = $0 }
  #expect(snapshot.timeline == nil)
}

@Test @MainActor func inFlightCommandCannotOverwriteANewerTrack() async throws {
  let reply = DispatchSemaphore(value: 0)
  let music = Music { action in
    guard action == .next else {
      Issue.record("Second command sent while the first was pending")
      return true
    }
    #expect(reply.wait(timeout: .now() + 2) == .success)
    return false
  }
  let first = MusicTrack(title: "A", artist: nil, album: nil, isPlaying: true)
  let second = MusicTrack(title: "B", artist: nil, album: nil, isPlaying: true)
  music.receive(MusicSnapshot(state: .track(first)))
  let pending = Task { await music.send(.next) }
  let deadline = ContinuousClock.now + .seconds(1)
  while !music.sending && ContinuousClock.now < deadline { await Task.yield() }
  try #require(music.sending)
  await music.send(.previous)
  music.receive(MusicSnapshot(state: .track(second)))
  reply.signal()
  await pending.value
  #expect(!music.commandFailed && !music.sending)
  #expect(music.snapshot.state == .track(second))
}

@Test func endingPlaybackClearsArtworkAndProgressTogether() throws {
  var feed = MusicFeed()
  var updates: [MusicSnapshot] = []
  let song = event(
    #"{"title":"A","playing":true,"artworkData":"\#(pixel)","durationMicros":90000000,"elapsedTimeMicros":5000000,"timestampEpochMicros":10000000}"#
  )
  let pause = event(#"{"playing":false}"#, diff: true)
  feed.consume(song + pause + event("{}")) { updates.append($0) }
  try #require(updates.count == 3)
  #expect(updates[1].timeline?.rate == 0)
  #expect(updates[1].artwork != nil)
  #expect(updates[2].state == .idle)
  #expect(updates[2].artwork == nil && updates[2].timeline == nil)
}

@Test @MainActor func browserSkipKeepsThePanelVisibleAcrossAnEmptySession() async {
  let music = Music { action in
    #expect(action == .next)
    return true
  }
  let first = MusicTrack(title: "A", artist: nil, album: nil, isPlaying: true)
  let next = MusicTrack(title: "B", artist: nil, album: nil, isPlaying: true)
  music.receive(MusicSnapshot(state: .track(first)))
  await music.send(.next)
  music.receive(MusicSnapshot())
  #expect(music.snapshot.state == .idle && music.changingTrack)
  #expect(music.display.state == .track(first))
  await music.send(.togglePlayPause)
  music.receive(MusicSnapshot(state: .track(next)))
  #expect(music.display.state == .track(next) && !music.changingTrack)
  music.receive(MusicSnapshot())
  #expect(music.display.state == .idle)
}
