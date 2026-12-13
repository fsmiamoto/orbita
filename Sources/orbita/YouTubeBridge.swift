import Foundation
import Network

// Chrome runs scripts/youtube-music-host, which relays Native Messaging frames
// unchanged through a socket in the user's private macOS temporary directory.
@MainActor final class YouTubeBridge {
  nonisolated static var installed: Bool {
    let hosts = "Library/Application Support/Google/Chrome/NativeMessagingHosts"
    return FileManager.default.fileExists(
      atPath: NSHomeDirectory() + "/\(hosts)/app.orbita.youtube_music.json")
  }

  private var listener: NWListener?
  private var connection: NWConnection?
  private var lock: FileHandle?
  private let path: String
  private let receive: (Data?) -> Void

  init(
    path: String = NSTemporaryDirectory() + "orbita-ytm.sock", receive: @escaping (Data?) -> Void
  ) {
    self.path = path
    self.receive = receive
  }

  func start() {
    guard listener == nil else { return }
    let parameters = NWParameters.tcp
    parameters.requiredLocalEndpoint = .unix(path: path)
    guard let listener = try? NWListener(using: parameters) else { return }
    // Recover a stale socket after a crash without displacing another running bar.
    let fd = open(path + ".lock", O_RDWR | O_CREAT | O_EXLOCK | O_NONBLOCK | O_CLOEXEC, 0o600)
    guard fd >= 0 else { return }
    lock = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
    unlink(path)
    self.listener = listener
    listener.newConnectionHandler = { [weak self, weak listener] client in
      Task { @MainActor in
        guard let self, let listener, self.listener === listener else {
          client.cancel()
          return
        }
        if let old = self.connection { self.disconnect(old) }
        self.connection = client
        client.start(queue: .main)
        self.read(client)
      }
    }
    listener.start(queue: .main)
  }

  func stop() {
    guard let listener else { return }
    listener.cancel()
    unlink(path)
    lock = nil
    self.listener = nil
    if let connection { disconnect(connection) }
  }

  private func disconnect(_ client: NWConnection) {
    guard client === connection else { return }
    connection = nil
    client.cancel()
    receive(nil)
  }

  // A native message starts with a four-byte host-endian JSON byte count.
  private func read(_ client: NWConnection, length: Int? = nil) {
    let count = length ?? 4
    client.receive(minimumIncompleteLength: count, maximumLength: count) {
      [weak self] data, _, complete, error in
      Task { @MainActor in
        guard let self, self.connection === client else { return }
        guard error == nil, let data, data.count == count else {
          self.disconnect(client)
          return
        }
        if length == nil {
          let size = Int(data.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) })
          guard (1...65536).contains(size) else { return self.disconnect(client) }
          self.read(client, length: size)
        } else {
          self.receive(data)
          if complete { self.disconnect(client) } else { self.read(client) }
        }
      }
    }
  }

  func send(_ data: Data) {
    guard let connection else { return }
    var packet = withUnsafeBytes(of: UInt32(data.count)) { Data($0) }
    packet.append(data)
    connection.send(
      content: packet,
      completion: .contentProcessed { [weak self] error in
        if error != nil { Task { @MainActor in self?.disconnect(connection) } }
      })
  }
}
