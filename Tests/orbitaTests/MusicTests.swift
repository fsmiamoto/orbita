import CoreGraphics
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

@Test func coverArtSamplesVisibleColorInSRGBAndSoftensExtremes() throws {
  let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
  let context = try #require(
    CGContext(
      data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 32, space: space,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
  context.clear(CGRect(x: 0, y: 0, width: 8, height: 8))
  let empty = try #require(context.makeImage())
  let transparent = CoverArt(empty)
  #expect(transparent.tint == nil)
  #expect(transparent.hue == nil)
  #expect(transparent.image == nil)

  context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
  context.fill(CGRect(x: 0, y: 0, width: 4, height: 8))
  let image = try #require(context.makeImage())
  let visible = CoverArt(image)
  #expect(visible.image === image)
  let hue = try #require(visible.hue)
  #expect(hue < 0.01 || hue > 0.99)  // Red straddles the hue wraparound.
  let tint = try #require(visible.tint)
  #expect((tint.colorSpace?.name as String?) == (CGColorSpace.sRGB as String))
  let rgba = try #require(tint.components)
  try #require(rgba.count == 4)
  #expect(rgba[0] > 0.7 && rgba[0] < 1)
  #expect(rgba[1] > 0 && rgba[1] < 0.3 && rgba[2] == rgba[1])
  #expect(rgba[3] == 1)

  context.setFillColor(gray: 0.6, alpha: 1)
  context.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
  let monochrome = try #require(context.makeImage())
  #expect(CoverArt(monochrome).hue == nil)
}

@Test func musicFeedScopesLateArtworkAndTintToTheCurrentTitle() throws {
  var feed = MusicFeed()
  var snapshot = MusicSnapshot()
  func update(_ payload: String) {
    feed.consume(event(payload, diff: true)) { snapshot = $0 }
  }
  let art = #"{"artworkData":"\#(pixel)"}"#
  update(#"{"title":"A"}"#)
  update(art)
  let cover = try #require(snapshot.artwork)
  let tint = try #require(cover.tint)
  update(#"{"playing":false,"elapsedTimeMicros":1000000}"#)
  #expect(snapshot.artwork?.image === cover.image)
  #expect(snapshot.artwork?.tint === tint)
  update(#"{"artist":"Original","album":"First"}"#)
  #expect(snapshot.artwork?.image === cover.image)
  update(#"{"title":"A","artist":"Cover band","album":"Live"}"#)
  #expect(snapshot.artwork == nil)
  update(art)
  update(#"{"album":"Studio"}"#)
  #expect(snapshot.artwork == nil)
  update(art)
  update(#"{"title":"B"}"#)
  #expect(snapshot.artwork == nil)
  update(art)
  #expect(snapshot.artwork?.tint != nil)
  update(#"{"title":null}"#)
  #expect(snapshot.state == .idle && snapshot.artwork == nil)
  update(art)
  update(#"{"title":"C"}"#)
  #expect(snapshot.artwork == nil)
  update(#"{"title":"D","artworkData":"\#(pixel)"}"#)
  #expect(snapshot.artwork?.tint != nil)
}

@Test(arguments: [false, true])
func musicFeedKeepsNewArtworkWhenInheritedMetadataIsReplaced(lateArtwork: Bool) throws {
  var feed = MusicFeed()
  var snapshot = MusicSnapshot()
  func update(_ payload: String) {
    feed.consume(event(payload, diff: true)) { snapshot = $0 }
  }
  update(#"{"title":"A","artist":"X","album":"First"}"#)
  if lateArtwork {
    update(#"{"title":"B"}"#)
    update(#"{"artworkData":"\#(pixel)"}"#)
  } else {
    update(#"{"title":"B","artworkData":"\#(pixel)"}"#)
  }
  let cover = try #require(snapshot.artwork)
  let tint = try #require(cover.tint)
  #expect(
    snapshot.state == .track(MusicTrack(title: "B", artist: "X", album: "First", isPlaying: nil)))
  update(#"{"artist":"Y"}"#)
  #expect(snapshot.artwork?.image === cover.image)
  update(#"{"album":"Second"}"#)
  #expect(snapshot.artwork?.image === cover.image)
  #expect(snapshot.artwork?.tint === tint)
  update(#"{"artist":"Z"}"#)
  #expect(snapshot.artwork == nil)
}

@Test func youtubeAppliesCachedArtworkOnlyToMatchingTracks() throws {
  let data = Data(
    """
    {"token":"tab","playing":true,"current":{"title":"A","artwork":"https://i.ytimg.com/a"},
     "queue":[{"title":"B","artwork":"https://i.ytimg.com/b"}]}
    """.utf8)
  var youtube = try #require(YouTubeSnapshot.decode(data))
  let current = try #require(youtube.current.thumbnail)
  let queued = try #require(youtube.queue.first?.thumbnail)
  var feed = MusicFeed()
  var artwork: CoverArt?
  feed.consume(event(#"{"title":"A","artworkData":"\#(pixel)"}"#)) { artwork = $0.artwork }
  let cover = try #require(artwork)
  youtube.apply([current: cover])
  #expect(youtube.display.artwork?.image === cover.image)
  #expect(youtube.queue.first?.artwork == nil)
  youtube.apply([queued: cover])
  #expect(youtube.display.artwork == nil)
  #expect(youtube.queue.first?.artwork?.tint === cover.tint)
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

@Test func musicFeedReusesOnlyConfirmedAlbumCover() throws {
  var feed = MusicFeed()
  var snapshot = MusicSnapshot()
  func update(_ payload: String) {
    feed.consume(event(payload, diff: true)) { snapshot = $0 }
  }
  update(#"{"title":"A","artist":"X","album":"First","artworkData":"\#(pixel)"}"#)
  let cover = try #require(snapshot.artwork)
  update(#"{"title":"B","artist":"X","album":"First"}"#)
  #expect(snapshot.artwork?.image === cover.image)
  #expect(snapshot.artwork?.tint === cover.tint)
  update(#"{"title":"C","artist":"X","album":"First","artworkData":null}"#)
  #expect(snapshot.artwork == nil)
  update(#"{"artworkData":"\#(pixel)"}"#)
  update(#"{"title":"D"}"#)
  #expect(snapshot.artwork == nil)
}
