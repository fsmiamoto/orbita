import Foundation

struct AutoHide {
  private(set) var hidden = false
  private var outsideSince: TimeInterval?
  private var showUntil: TimeInterval = 0

  mutating func update(
    enabled: Bool, pointer: CGPoint, frame: CGRect, heldOpen: Bool, now: TimeInterval,
    workspaceChanged: Bool = false
  ) {
    if workspaceChanged { showUntil = now + 1.5 }
    if !enabled { showUntil = 0 }
    // The screen's top edge can be exactly maxY, which CGRect.contains excludes.
    let bottom = hidden ? frame.maxY - 10 : frame.minY
    let inside =
      (frame.minX...frame.maxX).contains(pointer.x)
      && (bottom...frame.maxY).contains(pointer.y)
    if !enabled || heldOpen || inside {
      hidden = false
      outsideSince = nil
    } else if let outsideSince {
      hidden = now >= showUntil && now - outsideSince >= 0.4
    } else {
      outsideSince = now
    }
  }
}
