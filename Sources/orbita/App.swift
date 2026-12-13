import SwiftUI

final class Panel: NSPanel {
  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }
  var dismiss: () -> Void = {}
  func contextMenu() -> NSMenu {
    let menu = NSMenu()
    let quit = menu.addItem(
      withTitle: tr("Quit orbita", "Sair do orbita"),
      action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
    quit.target = NSApp
    return menu
  }
  override func sendEvent(_ event: NSEvent) {
    if event.type == .keyDown, event.keyCode == 53 {
      dismiss()
      return
    }
    guard event.type == .rightMouseDown else {
      super.sendEvent(event)
      return
    }
    dismiss()
    let menu = contextMenu()
    NSMenu.popUpContextMenu(menu, with: event, for: contentView!)
  }
}

@main @MainActor final class App: NSObject, NSApplicationDelegate {
  static func main() {
    let app = NSApplication.shared
    let delegate = App()
    app.setActivationPolicy(.accessory)
    app.delegate = delegate
    withExtendedLifetime(delegate) { app.run() }
  }
  let spaces = Spaces()
  let drawer = Drawer()
  let metrics = Metrics()
  let samples = Samples()
  var outside: Any?
  var geometry: CGSize = .zero
  var signals: [DispatchSourceSignal] = []
  func applicationWillTerminate(_ notification: Notification) { spaces.stop() }
  var panel: Panel!
  static func offset(_ args: [String], bundled: Bool) -> CGFloat {
    if args.contains("--preview") { return 54 }
    return bundled || args.contains("--live") ? 0 : 54
  }
  func applicationDidFinishLaunching(_ notification: Notification) {
    _ = customSVGs
    panel = Panel(
      contentRect: .zero, styleMask: [.nonactivatingPanel, .borderless], backing: .buffered,
      defer: false)
    panel.dismiss = { [weak self] in self?.drawer.dismiss() }
    panel.acceptsMouseMovedEvents = true
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = false
    panel.hidesOnDeactivate = false
    panel.level = .statusBar
    panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
    for sig in [SIGINT, SIGTERM] {
      signal(sig, SIG_IGN)
      let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
      source.setEventHandler { NSApp.terminate(nil) }
      source.resume()
      signals.append(source)
    }
    spaces.resized = { [weak self] in self?.layout() }
    drawer.resize = { [weak self] in self?.layout() }
    outside = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) {
      [weak self] _ in
      self?.drawer.dismiss()
    }
    metrics.start(data: samples)
    samples.start()
    spaces.start()
    layout()
    panel.orderFrontRegardless()
  }
  func applicationDidChangeScreenParameters(_ notification: Notification) {
    if panel != nil { layout() }
  }
  func layout() {
    guard let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.main
    else { return }
    let h = max(38, screen.safeAreaInsets.top)
    let y = screen.frame.maxY - Self.offset(
      CommandLine.arguments, bundled: Bundle.main.bundleURL.pathExtension == "app")
    let left = screen.auxiliaryTopLeftArea?.maxX ?? screen.frame.midX - 105
    let right = screen.auxiliaryTopRightArea?.minX ?? screen.frame.midX + 105
    let gap = right - left + 24
    let rail = CGFloat(spaces.reservedCount) * 33
    let width = rail + gap + Widget.total + 26
    let size = CGSize(width: gap, height: h)
    if geometry != size {
      geometry = size
      let host = NSHostingView(
        rootView: Island(
          height: h, gap: gap, spaces: spaces, drawer: drawer, samples: samples, metrics: metrics))
      host.sizingOptions = []
      panel.contentView = host
    }
    let total = h + drawer.reserved
    panel.setFrame(
      NSRect(x: left - 12 - rail - 13, y: y - total, width: width, height: total), display: true)
  }
}
