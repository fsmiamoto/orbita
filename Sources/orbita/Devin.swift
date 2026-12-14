import Combine
import Foundation

struct DevinSnapshot: Decodable, Equatable {
  struct Bot: Decodable, Identifiable, Equatable {
    let id: String
    let name: String
    let preview: String
  }

  let bots: [Bot]

  static func decode(_ data: Data) -> Self? {
    guard let result = try? JSONDecoder().decode(Self.self, from: data),
      result.bots.count <= 32
    else { return nil }
    var seen = Set<String>()
    for bot in result.bots {
      guard bot.id.utf8.count == 32,
        bot.id.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }),
        seen.insert(bot.id).inserted,
        !bot.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
        bot.name.unicodeScalars.count <= 80, bot.preview.unicodeScalars.count <= 200
      else { return nil }
    }
    return result
  }

  func command(for id: String) -> Data? {
    guard bots.contains(where: { $0.id == id }) else { return nil }
    return try? JSONEncoder().encode(["open": id])
  }
}

@MainActor final class Devin: ObservableObject {
  // A disconnected home tab is different from an up-to-date, empty inbox.
  @Published private(set) var snapshot: DevinSnapshot?
  private lazy var bridge = BrowserBridge(.devin) { [weak self] data in
    if OrbitaConfig.current.devinEnabled { self?.receive(data) }
  }

  nonisolated static var enabled: Bool {
    OrbitaConfig.current.devinEnabled && BrowserFeed.devin.installed
  }

  func start() {
    guard BrowserFeed.devin.installed else { return }
    // Keep the channel idle when disabled so the extension needn't poll.
    let greeting = try? JSONEncoder().encode(["enabled": OrbitaConfig.current.devinEnabled])
    bridge.start(greeting: greeting)
  }

  func stop() { bridge.stop() }

  func receive(_ data: Data?) {
    let next = data.flatMap(DevinSnapshot.decode)
    if snapshot != next { snapshot = next }
  }

  func open(_ bot: DevinSnapshot.Bot) {
    guard let command = snapshot?.command(for: bot.id) else { return }
    bridge.send(command)
  }
}
