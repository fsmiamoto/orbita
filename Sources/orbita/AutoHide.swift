import Foundation

struct AutoHide {
  private var autoHidden = false
  private var wasFullScreen = false
  private var yieldingToMenu = false
  private var edgeSince: TimeInterval?
  var hidden: Bool { autoHidden || yieldingToMenu }
  private var outsideSince: TimeInterval?
  private var showUntil: TimeInterval = 0

  mutating func update(
    enabled: Bool, pointer: CGPoint, frame: CGRect, heldOpen: Bool, now: TimeInterval,
    workspaceChanged: Bool = false, menuBar: CGRect? = nil, fullScreen: Bool = false
  ) {
    let enteringFullScreen = fullScreen && !wasFullScreen
    wasFullScreen = fullScreen
    let overBar = (frame.minX...frame.maxX).contains(pointer.x)
    updateMenuAccess(menuBar, pointer: pointer, now: now, allowDwell: !fullScreen || !overBar)
    if workspaceChanged { showUntil = now + 1.5 }
    if !enabled || fullScreen { showUntil = 0 }
    // The screen's top edge can be exactly maxY, which CGRect.contains excludes.
    let bottom = autoHidden && !fullScreen ? frame.maxY - 10 : frame.minY
    let inside = overBar && (bottom...frame.maxY).contains(pointer.y)
    if enteringFullScreen && !inside {
      autoHidden = true
      outsideSince = now
    } else if !(enabled || fullScreen) || heldOpen || inside {
      autoHidden = false
      outsideSince = nil
    } else if let outsideSince {
      autoHidden = now >= showUntil && (autoHidden || now - outsideSince >= 0.4)
    } else {
      outsideSince = now
    }
  }

  // Keep the whole menu strip accessible, even when moving sideways off the island.
  private mutating func updateMenuAccess(
    _ bar: CGRect?, pointer: CGPoint, now: TimeInterval, allowDwell: Bool
  ) {
    guard let bar, (bar.minX..<bar.maxX).contains(pointer.x),
      (bar.minY...bar.maxY).contains(pointer.y)
    else {
      edgeSince = nil
      yieldingToMenu = false
      return
    }
    if yieldingToMenu { return }
    guard allowDwell, pointer.y >= bar.maxY - 1 else {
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
