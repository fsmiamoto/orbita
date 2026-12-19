import SwiftUI

enum Surface: Hashable {
  case workspace(String)
  case widget(Widget)
}

@MainActor final class Drawer: ObservableObject {
  enum State: Hashable {
    case compact
    case peek(Surface)
    case pinned(Surface)
    var item: Surface? {
      switch self {
      case .compact: nil
      case .peek(let item), .pinned(let item): item
      }
    }
    var pinned: Bool { if case .pinned = self { true } else { false } }
    var height: CGFloat { pinned ? 174 : item == nil ? 0 : 44 }
  }
  let clock = ClockSession()
  @Published private(set) var state = State.compact
  private(set) var reserved: CGFloat = 0
  var resize: () -> Void = {}
  private var pending: Task<Void, Never>?
  private var shrink: Task<Void, Never>?
  private var hovered: Surface?
  private var inside = false

  func hover(_ item: Surface, _ over: Bool) {
    if !over {
      guard hovered == item else { return }
      hovered = nil
      pending?.cancel()
      return
    }
    inside = true
    guard hovered != item else { return }
    hovered = item
    pending?.cancel()
    guard !state.pinned else { return }
    let delay: Duration = item == .widget(.music) ? .milliseconds(90) : .milliseconds(190)
    pending = Task {
      do { try await Task.sleep(for: delay) } catch { return }
      guard !Task.isCancelled else { return }
      present(.peek(item))
    }
  }
  func island(_ over: Bool) {
    inside = over
    if over {
      if hovered == nil { pending?.cancel() }
    } else {
      hovered = nil
      pending?.cancel()
      guard !state.pinned else { return }
      pending = Task {
        do { try await Task.sleep(for: .milliseconds(125)) } catch { return }
        if !inside { dismiss() }
      }
    }
  }
  func reconcile(_ map: MapState) {
    func stale(_ item: Surface?) -> Bool {
      guard case .workspace(let name) = item else { return false }
      return !map.online || !map.names.contains(name)
    }
    if stale(hovered) {
      hovered = nil
      pending?.cancel()
    }
    if stale(state.item) { dismiss() }
  }
  func click(_ item: Surface) {
    switch item {
    case .workspace: dismiss()
    case .widget: togglePin(item)
    }
  }
  func togglePin(_ item: Surface) {
    pending?.cancel()
    present(state == .pinned(item) ? .compact : .pinned(item))
  }
  func dismiss() {
    pending?.cancel()
    present(.compact)
  }
  private func present(_ next: State) {
    guard state != next else { return }
    shrink?.cancel()
    if next.height > reserved {
      reserved = next.height
      resize()
    }
    state = next
    if next.height < reserved {
      shrink = Task {
        do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
        reserved = next.height
        resize()
      }
    }
  }
}
