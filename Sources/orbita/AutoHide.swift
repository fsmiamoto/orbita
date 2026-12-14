import Foundation

struct AutoHide {
  private var autoHidden = false
  private var yieldingToMenu = false
  private var edgeSince: TimeInterval?
  var hidden: Bool { autoHidden || yieldingToMenu }
  private var outsideSince: TimeInterval?
  private var showUntil: TimeInterval = 0

  mutating func update(
    enabled: Bool, pointer: CGPoint, frame: CGRect, heldOpen: Bool, now: TimeInterval,
    workspaceChanged: Bool = false, menuBar: CGRect? = nil
  ) {
    updateMenuAccess(menuBar, pointer: pointer, now: now)
    if workspaceChanged { showUntil = now + 1.5 }
    if !enabled { showUntil = 0 }
    // The screen's top edge can be exactly maxY, which CGRect.contains excludes.
    let bottom = autoHidden ? frame.maxY - 10 : frame.minY
    let inside =
      (frame.minX...frame.maxX).contains(pointer.x)
      && (bottom...frame.maxY).contains(pointer.y)
    if !enabled || heldOpen || inside {
      autoHidden = false
      outsideSince = nil
    } else if let outsideSince {
      autoHidden = now >= showUntil && now - outsideSince >= 0.4
    } else {
      outsideSince = now
    }
  }

  // Keep the whole menu strip accessible, even when moving sideways off the island.
  private mutating func updateMenuAccess(_ bar: CGRect?, pointer: CGPoint, now: TimeInterval) {
    guard let bar, (bar.minX..<bar.maxX).contains(pointer.x),
      (bar.minY...bar.maxY).contains(pointer.y)
    else {
      edgeSince = nil
      yieldingToMenu = false
      return
    }
    if yieldingToMenu { return }
    guard pointer.y >= bar.maxY - 1 else {
      edgeSince = nil
      return
    }
    if let edgeSince {
      yieldingToMenu = now - edgeSince >= 0.3
    } else {
      edgeSince = now
    }
  }
}
