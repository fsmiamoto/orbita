import Foundation
import ImageIO

struct YouTubeTrack: Decodable, Sendable {
  let title: String
  let artist: String?
  private let url: String?
  var artwork: CoverArt?

  enum CodingKeys: String, CodingKey {
    case title, artist
    case url = "artwork"
  }

  var thumbnail: URL? {
    guard let url, let source = URL(string: url), source.scheme == "https",
      let host = source.host, source.user == nil, source.password == nil, source.port == nil,
      host == "i.ytimg.com" || host.hasSuffix(".googleusercontent.com")
        || host.hasSuffix(".ggpht.com")
    else { return nil }
    return source
  }
}

struct YouTubeSnapshot: Decodable, Sendable {
  private static let queueLimit = 12

  let token: String
  var current: YouTubeTrack
  var queue: [YouTubeTrack]
  let liked: Bool?
  let playing: Bool
  private let elapsed: Double?
  private let duration: Double?
  private let timestamp = Date()

  enum CodingKeys: CodingKey {
    case token, current, queue, liked, playing, elapsed, duration
  }

  static func decode(_ data: Data) -> Self? {
    guard var result = try? JSONDecoder().decode(Self.self, from: data),
      !result.token.isEmpty, !result.current.title.isEmpty
    else { return nil }
    result.queue = Array(result.queue.prefix(Self.queueLimit))
    return result
  }

  var timeline: PlaybackTimeline? {
    guard let duration, duration > 0, duration < 1e9, let elapsed else { return nil }
    return PlaybackTimeline(
      duration: duration, elapsed: min(duration, max(0, elapsed)), timestamp: timestamp,
      rate: playing ? 1 : 0)
  }

  var display: MusicSnapshot {
    let track = MusicTrack(
      title: current.title, artist: current.artist, album: nil, isPlaying: playing)
    return MusicSnapshot(state: .track(track), artwork: current.artwork, timeline: timeline)
  }

  func command(_ action: String, value: Double) -> Data? {
    switch action {
    case "select":
      guard let index = Int(exactly: value), queue.indices.contains(index) else { return nil }
    case "seek": guard let timeline, (0...timeline.duration).contains(value) else { return nil }
    case "like": guard liked != nil else { return nil }
    case "toggle", "previous", "next": break
    default: return nil
    }
    return try? JSONSerialization.data(withJSONObject: [
      "action": action, "token": token, "value": value,
    ])
  }

  var urls: Set<URL> { Set(([current] + queue).compactMap(\.thumbnail)) }

  mutating func apply(_ covers: [URL: CoverArt]) {
    current.artwork = current.thumbnail.flatMap { covers[$0] }
    for index in queue.indices {
      queue[index].artwork = queue[index].thumbnail.flatMap { covers[$0] }
    }
  }
}

// Only request public thumbnails, without browser credentials or a disk cache.
enum YouTubeArtwork {
  private static let session = URLSession(
    configuration: .ephemeral, delegate: NoRedirects(), delegateQueue: nil)

  private final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(
      _ session: URLSession, task: URLSessionTask,
      willPerformHTTPRedirection response: HTTPURLResponse,
      newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) { completionHandler(nil) }
  }

  static func load(_ url: URL) async -> CoverArt? {
    guard
      let (data, response) = try? await session.data(for: URLRequest(url: url, timeoutInterval: 6)),
      data.count < 4_194_304, response.mimeType?.hasPrefix("image/") == true,
      let source = CGImageSourceCreateWithData(data as CFData, nil)
    else { return nil }
    return CGImageSourceCreateThumbnailAtIndex(
      source, 0,
      [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceThumbnailMaxPixelSize: 384,
        kCGImageSourceShouldCacheImmediately: true,
      ] as CFDictionary
    ).map(CoverArt.init)
  }
}
