import AppKit
import Combine
import Darwin
import Foundation
import ImageIO

struct MusicTrack: Equatable, Sendable {
  let title: String
  let artist: String?
  let album: String?
  let isPlaying: Bool?
}

enum MusicState: Equatable, Sendable {
  case unavailable, idle
  case track(MusicTrack)
}

enum MusicAction: String, Sendable {
  case previous = "previous-track"
  case togglePlayPause = "toggle-play-pause"
  case next = "next-track"
}

// Sample once on the thumbnail decoder's queue, not when rendering a snapshot.
struct CoverArt: Sendable {
  let image: CGImage?
  let tint: CGColor?
  let hue: CGFloat?

  init(_ image: CGImage) {
    tint = Self.sample(image)
    // Keep the configured accent for monochrome covers.
    if let tint, let color = NSColor(cgColor: tint), color.saturationComponent > 0.06 {
      hue = color.hueComponent
    } else {
      hue = nil
    }
    // Cache even transparent thumbnails, but show the note instead of a blank cover.
    self.image = tint == nil ? nil : image
  }

  private static func sample(_ image: CGImage) -> CGColor? {
    guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
    let side = 8
    var pixels = [UInt8](repeating: 0, count: side * side * 4)
    pixels.withUnsafeMutableBytes { buffer in
      let context = CGContext(
        data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8,
        bytesPerRow: side * 4, space: space,
        bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue
          | CGImageAlphaInfo.premultipliedLast.rawValue)
      context?.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
    }

    // Favor colorful regions over neutral borders. Premultiplied RGB already
    // accounts for opacity; mix in a little gray to soften extreme colors.
    var red = 0
    var green = 0
    var blue = 0
    var alpha = 0
    for i in stride(from: 0, to: pixels.count, by: 4) {
      let r = Int(pixels[i])
      let g = Int(pixels[i + 1])
      let b = Int(pixels[i + 2])
      let weight = 64 + max(r, g, b) - min(r, g, b)
      red += r * weight
      green += g * weight
      blue += b * weight
      alpha += Int(pixels[i + 3]) * weight
    }
    guard alpha > 0 else { return nil }
    func soft(_ value: Int) -> CGFloat { 0.125 + 0.75 * CGFloat(value) / CGFloat(alpha) }
    return CGColor(colorSpace: space, components: [soft(red), soft(green), soft(blue), 1])
  }
}

struct MusicSnapshot: Sendable {
  var state = MusicState.idle
  var artwork: CoverArt?
  var timeline: PlaybackTimeline?
}

struct PlaybackTimeline: Sendable {
  let duration: Double
  let elapsed: Double
  let timestamp: Date
  let rate: Double

  func fraction(at date: Date) -> Double {
    let position = elapsed + max(0, date.timeIntervalSince(timestamp)) * rate
    return min(1, max(0, position / duration))
  }
}

// media-control sends a full snapshot, then sparse changes (null removes a field).
// Keep only display fields and a small decoded cover, never the base64 payload.
struct MusicFeed {
  private var line = Data()
  private var skipping = false
  private var fields: [String: Any] = [:]
  private var recordingArtist: String?
  private var recordingAlbum: String?
  private var cover: CoverArt?
  private static let keys = [
    "title", "artist", "album", "playing", "playbackRate",
    "elapsedTimeMicros", "timestampEpochMicros", "durationMicros",
  ]

  static func listen(to reader: FileHandle, emit: (MusicSnapshot) -> Void) {
    var feed = MusicFeed()
    var buffer = [UInt8](repeating: 0, count: 65_536)
    while true {
      // FileHandle.read(upToCount:) can wait for a full buffer on a live pipe.
      let count = read(reader.fileDescriptor, &buffer, buffer.count)
      if count < 0 && errno == EINTR { continue }
      guard count > 0 else { return }
      autoreleasepool { feed.consume(Data(buffer.prefix(count)), emit: emit) }
    }
  }

  mutating func consume(_ bytes: Data, emit: (MusicSnapshot) -> Void) {
    var remaining = bytes[...]
    while !remaining.isEmpty {
      let end = remaining.firstIndex(of: 10) ?? remaining.endIndex
      if line.count + remaining.distance(from: remaining.startIndex, to: end) > 8_388_608 {
        skipping = true
      }
      if !skipping { line.append(remaining[..<end]) }
      guard end != remaining.endIndex else { return }
      if skipping {
        reset()
        emit(MusicSnapshot(state: .unavailable))
      } else if !line.isEmpty, let update = parse() {
        emit(update)
      }
      line = Data()
      skipping = false
      remaining = remaining[(end + 1)...]
    }
  }

  private mutating func reset() {
    fields.removeAll()
    recordingArtist = nil
    recordingAlbum = nil
    cover = nil
  }

  private mutating func parse() -> MusicSnapshot? {
    guard let message = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
      message["type"] as? String == "data", let diff = message["diff"] as? Bool,
      let payload = message["payload"] as? [String: Any]
    else { return nil }
    if !diff { reset() }
    if diff && payload["artworkData"] == nil && !Self.keys.contains(where: { payload[$0] != nil }) {
      return nil
    }
    func text(_ key: String) -> String? {
      guard let value = (fields[key] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
        !value.isEmpty
      else { return nil }
      return value
    }
    let previousTitle = text("title")
    for key in Self.keys {
      if let value = payload[key] { fields[key] = value is NSNull ? nil : value }
    }
    let title = text("title")
    let artist = text("artist")
    let album = text("album")
    // Omitted fields carry over for display, but only metadata confirmed for
    // this recording can invalidate its artwork on a later diff.
    // A title-only change could be the start of a different album. Only
    // reuse a shared cover when the new track confirms both fields.
    let sameAlbum =
      payload["album"] != nil && album != nil && album == recordingAlbum
      && payload["artist"] != nil && artist != nil && artist == recordingArtist
    if (title != previousTitle && (title == nil || !sameAlbum))
      || (recordingArtist != nil && artist != recordingArtist)
      || (recordingAlbum != nil && album != recordingAlbum)
    {
      recordingArtist = nil
      recordingAlbum = nil
      cover = nil
    }
    guard let title else { return MusicSnapshot() }
    if payload["artist"] != nil { recordingArtist = artist }
    if payload["album"] != nil { recordingAlbum = album }
    if let artwork = payload["artworkData"] { cover = Self.thumbnail(artwork) }
    let rate = fields["playbackRate"] as? Double
    let playing = fields["playing"] as? Bool ?? rate.map { $0 > 0 }
    let track = MusicTrack(title: title, artist: artist, album: album, isPlaying: playing)
    var snapshot = MusicSnapshot(state: .track(track), artwork: cover)
    if let duration = fields["durationMicros"] as? Double, duration > 0,
      let elapsed = fields["elapsedTimeMicros"] as? Double,
      let timestamp = fields["timestampEpochMicros"] as? Double
    {
      snapshot.timeline = PlaybackTimeline(
        duration: duration / 1e6, elapsed: elapsed / 1e6,
        timestamp: Date(timeIntervalSince1970: timestamp / 1e6),
        rate: playing == true ? rate ?? 1 : 0)
    }
    return snapshot
  }

  private static func thumbnail(_ value: Any) -> CoverArt? {
    guard let encoded = value as? String, let data = Data(base64Encoded: encoded),
      let source = CGImageSourceCreateWithData(data as CFData, nil)
    else { return nil }
    return CGImageSourceCreateThumbnailAtIndex(
      source, 0,
      [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceCreateThumbnailWithTransform: true,
        kCGImageSourceThumbnailMaxPixelSize: 256,
        kCGImageSourceShouldCacheImmediately: true,
      ] as CFDictionary
    ).map(CoverArt.init)
  }
}

@MainActor final class Music: ObservableObject {
  nonisolated static let binary = [
    "/opt/homebrew/bin/media-control", "/usr/local/bin/media-control",
  ]
  .first(where: FileManager.default.isExecutableFile(atPath:))

  @Published private(set) var snapshot = MusicSnapshot()
  @Published private(set) var sending = false
  @Published private(set) var commandFailed = false
  @Published private var departing: MusicSnapshot?
  var display: MusicSnapshot {
    youtube?.display ?? (snapshot.state == .idle ? departing ?? snapshot : snapshot)
  }
  var changingTrack: Bool { youtube == nil && snapshot.state == .idle && departing != nil }
  private var clearDeparture: Task<Void, Never>?
  private var stream: Process?
  private var retry: Task<Void, Never>?
  private let run: @Sendable (MusicAction) -> Bool

  init(
    run: @escaping @Sendable (MusicAction) -> Bool = { action in
      guard let binary else { return false }
      return command(binary, [action.rawValue], timeout: 1) != nil
    }
  ) {
    self.run = run
  }

  @Published private var browser: YouTubeSnapshot?
  @Published private(set) var youtubePinned = true
  private var thumbnails: [URL: CoverArt] = [:]
  private var downloads: [URL: Task<Void, Never>] = [:]
  private lazy var bridge = BrowserBridge(.youtubeMusic) { [weak self] in self?.receiveYouTube($0) }
  var youtubeAvailable: Bool { browser != nil }

  var youtube: YouTubeSnapshot? {
    guard let browser else { return nil }
    if !youtubePinned, case .track(let active) = snapshot.state,
      active.title.caseInsensitiveCompare(browser.current.title) != .orderedSame
    {
      return nil
    }
    return browser
  }

  func toggleYouTubePin() { youtubePinned.toggle() }

  func receiveYouTube(_ data: Data?) {
    var next = data.flatMap(YouTubeSnapshot.decode)
    let urls = next?.urls ?? []
    for (url, task) in downloads where !urls.contains(url) {
      task.cancel()
      downloads[url] = nil
    }
    thumbnails = thumbnails.filter { urls.contains($0.key) }
    next?.apply(thumbnails)
    browser = next
    for url in urls where thumbnails[url] == nil && downloads[url] == nil {
      downloads[url] = Task { [weak self] in
        let cover = await YouTubeArtwork.load(url)
        guard !Task.isCancelled, let self else { return }
        downloads[url] = nil
        if let cover {
          thumbnails[url] = cover
          browser?.apply(thumbnails)
        }
      }
    }
  }

  func sendYouTube(_ action: String, value: Double = 0) {
    guard let data = youtube?.command(action, value: value) else { return }
    bridge.send(data)
  }

  func start() {
    if BrowserFeed.youtubeMusic.installed { bridge.start() }
    startStream()
  }

  private func startStream() {
    guard let binary = Self.binary, stream == nil else { return }
    let process = Process()
    let pipe = Pipe()
    process.executableURL = URL(fileURLWithPath: binary)
    process.arguments = ["stream", "--micros"]
    process.standardInput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    process.standardOutput = pipe
    stream = process
    do { try process.run() } catch {
      disconnected(process)
      return
    }

    // Read chunks off the main actor. One artwork line can span many pipe buffers.
    DispatchQueue.global(qos: .utility).async { [weak self] in
      MusicFeed.listen(to: pipe.fileHandleForReading) { update in
        DispatchQueue.main.async { [weak self] in
          guard let self, self.stream === process else { return }
          self.receive(update)
        }
      }
      DispatchQueue.main.async { [weak self] in self?.disconnected(process) }
    }
  }

  private func disconnected(_ process: Process) {
    guard stream === process else { return }
    stream = nil
    receive(MusicSnapshot(state: .unavailable))
    retry = Task { [weak self] in
      do { try await Task.sleep(for: .seconds(3)) } catch { return }
      self?.startStream()
    }
  }

  func stop() {
    bridge.stop()
    receiveYouTube(nil)
    retry?.cancel()
    endSkip()
    if let stream, stream.isRunning { stream.terminate() }
    stream = nil
  }

  func receive(_ next: MusicSnapshot) {
    if departing != nil, next.state != .idle, next.state != snapshot.state { endSkip() }
    if snapshot.state != next.state { commandFailed = false }
    snapshot = next
  }

  private func endSkip() {
    clearDeparture?.cancel()
    clearDeparture = nil
    departing = nil
  }

  func send(_ action: MusicAction) async {
    if youtube != nil {
      switch action {
      case .previous: sendYouTube("previous")
      case .togglePlayPause: sendYouTube("toggle")
      case .next: sendYouTube("next")
      }
      return
    }
    guard !sending, case .track = snapshot.state else { return }
    let original = snapshot.state
    // Browsers can briefly clear the session between tracks. Preserve only
    // the display during this gap. Commands still require a live session.
    if departing != nil { endSkip() }
    if action != .togglePlayPause {
      departing = snapshot
      clearDeparture = Task { [weak self] in
        do { try await Task.sleep(for: .seconds(3)) } catch { return }
        self?.endSkip()
      }
    }
    sending = true
    commandFailed = false
    let success = await Task.detached(priority: .userInitiated) { [run] in run(action) }.value
    if !success { endSkip() }
    commandFailed = !success && snapshot.state == original
    sending = false
  }
}
