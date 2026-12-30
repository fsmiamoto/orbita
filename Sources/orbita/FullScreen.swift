import AppKit

struct FullScreenDisplay: Equatable, Sendable {
  let bounds: CGRect
  let safeAreaTop: CGFloat

  // Window Server uses a top-left origin, including on secondary displays.
  @MainActor static func display(for screen: NSScreen) -> Self? {
    guard
      let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")]
        as? CGDirectDisplayID
    else { return nil }
    return Self(bounds: CGDisplayBounds(id), safeAreaTop: screen.safeAreaInsets.top)
  }

  func isFilled(by window: CGRect) -> Bool {
    // AppKit can leave an extra point below the camera housing in full screen.
    let top = window.minY - bounds.minY
    return !bounds.isEmpty && abs(window.minX - bounds.minX) <= 1
      && abs(window.maxX - bounds.maxX) <= 1 && abs(window.maxY - bounds.maxY) <= 1
      && (abs(top) <= 1 || abs(top - safeAreaTop) <= 1)
  }

  // Read only window metadata, off the main actor. A failed read isn't a Space change.
  func hasFullScreenWindow() async -> Bool? {
    guard
      let windows = CGWindowListCopyWindowInfo(
        [.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
    else { return nil }
    return windows.contains { window in
      guard window[kCGWindowLayer as String] as? Int == 0,
        let alpha = window[kCGWindowAlpha as String] as? Double, alpha > 0,
        let rect = window[kCGWindowBounds as String] as? NSDictionary,
        let frame = CGRect(dictionaryRepresentation: rect)
      else { return false }
      return isFilled(by: frame)
    }
  }
}
