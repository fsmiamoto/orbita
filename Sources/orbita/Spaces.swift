import Foundation

// Short local readouts only; never run on the UI thread.
func command(_ path: String, _ args: [String], timeout: TimeInterval = 2) -> String? {
  let process = Process()
  let pipe = Pipe()
  process.executableURL = URL(fileURLWithPath: path)
  process.arguments = args
  process.standardOutput = pipe
  process.standardError = FileHandle.nullDevice
  process.standardInput = FileHandle.nullDevice
  let finished = DispatchSemaphore(value: 0)
  process.terminationHandler = { _ in finished.signal() }
  do { try process.run() } catch { return nil }
  let deadline = DispatchTime.now() + timeout
  defer { if process.isRunning { process.terminate() } }
  // A descendant may inherit stdout. Neither EOF nor child exit is guaranteed.
  var descriptor = pollfd(
    fd: pipe.fileHandleForReading.fileDescriptor, events: Int16(POLLIN), revents: 0)
  var buffer = [UInt8](repeating: 0, count: 4096)
  var data = Data()
  while true {
    let now = DispatchTime.now()
    guard now < deadline else { return nil }
    let remaining = Int32((deadline.uptimeNanoseconds - now.uptimeNanoseconds) / 1_000_000)
    guard poll(&descriptor, 1, remaining) > 0 else { return nil }
    let count = read(descriptor.fd, &buffer, buffer.count)
    guard count >= 0 else { return nil }
    if count == 0 { break }
    data.append(contentsOf: buffer.prefix(count))
    guard data.count <= 1_048_576 else { return nil }
  }
  guard finished.wait(timeout: deadline) == .success else { return nil }
  guard process.terminationStatus == 0 else { return nil }
  return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .newlines)
}

struct MapState: Equatable {
  var names: [String] = []
  var focus = ""
  var online = false
  var emptyFocus = false
  var index: Int { names.firstIndex(of: focus) ?? 0 }

  struct Slot: Identifiable {
    let id: String
    let offset: Double
  }
  static let slotWidth = 33.0
  var railWidth: Double { Double(max(1, names.count)) * Self.slotWidth }
  private func offset(_ index: Int) -> Double {
    railWidth - Double(index + 1) * Self.slotWidth
  }
  var target: Double { offset(index) + Self.slotWidth / 2 }
  var slots: [Slot] {
    names.enumerated().map { Slot(id: $1, offset: offset($0)) }
  }

  mutating func reconcile(_ occupied: String?, all: () -> String?) {
    online = false
    guard let occupied else { return }
    func rows(_ text: String) -> [(String, Bool)] {
      text.split(separator: "\n").compactMap { line in
        guard let split = line.lastIndex(of: "|") else { return nil }
        return (String(line[..<split]), line[split...] == "|true")
      }
    }
    let occupiedRows = rows(occupied)
    var list = occupiedRows
    if !list.contains(where: { $0.1 }) {
      guard let full = all() else { return }
      let visible = Set(list.map(\.0))
      list = rows(full).filter { $0.1 || visible.contains($0.0) }
    }
    guard let active = list.first(where: { $0.1 }) else { return }
    names = list.map(\.0)
    focus = active.0
    emptyFocus = !occupiedRows.contains { $0.0 == focus }
    online = true
  }
}

@MainActor final class Spaces: ObservableObject {
  @Published private(set) var map = MapState()
  private var shrink: Task<Void, Never>?
  private(set) var reservedCount = 1
  private func publish(_ next: MapState) {
    guard map != next else { return }
    let count = max(1, next.names.count)
    let resizedMap = next.names.count != map.names.count
    let switched = map.online && next.online && map.focus != next.focus
    map = next
    if switched { focusChanged() }
    guard resizedMap else { return }
    shrink?.cancel()
    if count < reservedCount {
      // The old leading tile may still be inside the moving highlight.
      shrink = Task {
        do { try await Task.sleep(for: .seconds(Glide.duration + 0.05)) } catch { return }
        reservedCount = count
        resized()
      }
    } else if count > reservedCount {
      reservedCount = count
      resized()
    }
  }
  var resized: () -> Void = {}
  var focusChanged: () -> Void = {}
  static let binary: String = {
    if let path = ProcessInfo.processInfo.environment["ORBITA_AEROSPACE"] { return path }
    // Finder and launchd don't usually include Homebrew in PATH.
    let appleSilicon = "/opt/homebrew/bin/aerospace"
    return FileManager.default.isExecutableFile(atPath: appleSilicon)
      ? appleSilicon : "/usr/local/bin/aerospace"
  }()
  private var order: [String] = []
  private var subscriber: Process?
  private(set) var refreshInFlight = false
  private var pending = false
  private let clicks = DispatchQueue(label: "orbita.clicks")

  func start() {
    let binary = Self.binary
    Task {
      order = await Task.detached {
        command(binary, ["list-workspaces", "--all"])?.components(separatedBy: "\n") ?? []
      }.value
    }
    Task {
      while !Task.isCancelled {
        subscribe()
        refresh()
        try? await Task.sleep(for: .seconds(subscriber?.isRunning == true ? 4 : 0.7))
      }
    }
  }
  func stop() {
    if let subscriber, subscriber.isRunning { subscriber.terminate() }
  }
  private func subscribe() {
    guard subscriber?.isRunning != true else { return }
    let process = Process()
    let pipe = Pipe()
    process.executableURL = URL(fileURLWithPath: Self.binary)
    process.arguments = [
      "subscribe", "--no-send-initial", "focused-workspace-changed", "focus-changed",
    ]
    process.standardOutput = pipe
    process.standardError = FileHandle.nullDevice
    do { try process.run() } catch { return }
    subscriber = process
    Task {
      do {
        for try await line in pipe.fileHandleForReading.bytes.lines {
          guard subscriber === process else { return }
          if let event = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
            event["_event"] as? String == "focused-workspace-changed",
            let name = event["workspace"] as? String
          {
            focused(name)
          }
          refresh()
        }
      } catch { stop() }
      refresh()
    }
  }
  func select(_ name: String) {
    let binary = Self.binary
    clicks.async {
      _ = command(binary, ["workspace", "--", name])
      Task { @MainActor in self.refresh() }
    }
  }
  private var focusGeneration = 0
  func focused(_ name: String) {
    focusGeneration += 1
    var next = map
    if name != map.focus {
      // An empty tile may have gained a window. Let the subscription’s next
      // refresh publish occupancy and focus together, with no guessed stop.
      guard !map.emptyFocus else { return }
      next.emptyFocus = !next.names.contains(name)
      if next.emptyFocus {
        guard order.contains(name), map.online, next.names.allSatisfy(order.contains) else {
          return
        }
        let visible = Set(next.names + [name])
        next.names = order.filter(visible.contains)
      }
      next.focus = name
    }
    publish(next)
  }

  private let query: @Sendable (MapState) async -> MapState
  init(query: (@Sendable (MapState) async -> MapState)? = nil) {
    let binary = Self.binary
    self.query =
      query ?? { map in
        await Task.detached {
          let format = ["--format", "%{workspace}|%{workspace-is-focused}"]
          var next = map
          next.reconcile(
            command(binary, ["list-workspaces", "--monitor", "all", "--empty", "no"] + format)
          ) {
            command(binary, ["list-workspaces", "--all"] + format)
          }
          return next
        }.value
      }
  }

  @discardableResult func refresh() -> Task<Void, Never>? {
    if refreshInFlight {
      pending = true
      return nil
    }
    refreshInFlight = true
    let generation = focusGeneration
    let initial = map
    return Task {
      var result = await query(initial)
      refreshInFlight = false
      // Coalesce bursts, but don't starve occupancy while focus events stream in.
      let again = pending
      pending = false
      if !result.online {
        result = map
        result.online = false
      } else if generation != focusGeneration {
        if !initial.emptyFocus, !result.emptyFocus, result.names.contains(map.focus) {
          result.focus = map.focus
        } else {
          result = map
        }
      }
      publish(result)
      if again { refresh() }
    }
  }
}
