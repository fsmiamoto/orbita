import Foundation
import Testing

@testable import orbita

private func song(_ liked: String = "false") -> Data {
  Data(
    """
    {"token":"tab-42","current":{"title":"One More Time","artist":"Daft Punk"},
     "queue":[{"title":"Around the World"},{"title":"Lady"},{"title":"Music"},{"title":"Extra"}],
     "liked":\(liked),"playing":false,"elapsed":32,"duration":240}
    """.utf8)
}

@Test func youtubeCommandsTargetTheDisplayedQueue() throws {
  let snapshot = try #require(YouTubeSnapshot.decode(song()))
  #expect(snapshot.queue.count == 4)
  #expect(snapshot.timeline?.elapsed == 32)
  #expect(snapshot.timeline?.rate == 0)
  let command = try #require(snapshot.command("select", value: 2))
  let dict = try #require(try JSONSerialization.jsonObject(with: command) as? [String: Any])
  #expect(dict["token"] as? String == "tab-42")
  #expect(dict["value"] as? Int == 2)
  #expect(dict["action"] as? String == "select")
  #expect(snapshot.command("select", value: 3) != nil)
  #expect(snapshot.command("select", value: 4) == nil)
  #expect(snapshot.command("select", value: -1) == nil)
  #expect(snapshot.command("seek", value: 30) != nil)
  #expect(snapshot.command("seek", value: 241) == nil)
  #expect(snapshot.command("like", value: 0) != nil)
  let signedOut = try #require(YouTubeSnapshot.decode(song("null")))
  #expect(signedOut.command("like", value: 0) == nil)
}

@Test func youtubeQueueIsBoundedToTwelveUpcomingTracks() throws {
  let queue = (0..<16).map { ["title": "Queue \($0)"] }
  let object: [String: Any] = [
    "token": "tab-42", "current": ["title": "Now playing"], "queue": queue,
    "liked": false, "playing": true,
  ]
  let data = try JSONSerialization.data(withJSONObject: object)
  let snapshot = try #require(YouTubeSnapshot.decode(data))
  #expect(snapshot.queue.count == 12)
  #expect(snapshot.queue.last?.title == "Queue 11")
  #expect(snapshot.command("select", value: 11) != nil)
  #expect(snapshot.command("select", value: 12) == nil)
}

@Test func youtubeThumbnailSourcesAreLimitedToImageHosts() throws {
  func allowed(_ url: String) throws -> Bool {
    let data = Data(#"{"title":"Track","artwork":"\#(url)"}"#.utf8)
    return try JSONDecoder().decode(YouTubeTrack.self, from: data).thumbnail != nil
  }
  #expect(try allowed("https://i.ytimg.com/vi/abc/hqdefault.jpg"))
  #expect(try allowed("https://lh3.googleusercontent.com/album"))
  #expect(try !allowed("http://i.ytimg.com/vi/abc/hqdefault.jpg"))
  #expect(try !allowed("https://i.ytimg.com.example.com/image"))
  #expect(try !allowed("file:///tmp/art"))
}

@Test @MainActor func youtubePinFollowsTheTabAcrossSystemSessionChanges() async {
  let music = Music { _ in false }
  let video = MusicTrack(title: "Video", artist: nil, album: nil, isPlaying: true)
  music.receiveYouTube(song())
  music.receive(MusicSnapshot(state: .track(video)))
  #expect(music.youtube?.current.title == "One More Time")
  #expect(music.display.timeline?.duration == 240)
  await music.send(.next)
  #expect(!music.commandFailed)
  music.toggleYouTubePin()
  #expect(music.youtube == nil && music.youtubeAvailable)
  #expect(music.display.state == .track(video))
  await music.send(.next)
  #expect(music.commandFailed)
  music.toggleYouTubePin()
  #expect(music.youtube?.current.title == "One More Time")
  music.receiveYouTube(Data(#"{"current":null}"#.utf8))
  #expect(!music.youtubeAvailable && music.display.state == .track(video))
  music.receiveYouTube(song())
  music.receiveYouTube(nil)
  #expect(!music.youtubeAvailable && music.display.state == .track(video))
}
