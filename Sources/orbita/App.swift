import SwiftUI

final class Panel: NSPanel {
  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }
  var dismiss: () -> Void = {}
  var isPinned: () -> Bool = { false }
  private var showingMenu = false
  private var autoHide = AutoHide()
  private var autoHideEnabled = false
  private var fullScreen = false
  var display: FullScreenDisplay?
  var menuBar: CGRect?

  func startTracking(autoHideEnabled: Bool) {
    self.autoHideEnabled = autoHideEnabled
    // A hidden panel passes clicks through, so tracking areas can't wake it.
    Task { [weak self] in
      while !Task.isCancelled, self != nil {
        self?.updateVisibility()
        try? await Task.sleep(for: .milliseconds(80))
      }
    }
    // Keep window queries independent of pointer tracking.
    Task { [weak self] in
      while !Task.isCancelled, self != nil {
        if let display = self?.display, let active = await display.hasFullScreenWindow(),
          display == self?.display, active != self?.fullScreen
        {
          self?.fullScreen = active
          self?.updateVisibility()
        }
        try? await Task.sleep(for: .milliseconds(500))
      }
    }
  }

  @objc func toggleAutoHide() {
    autoHideEnabled.toggle()
    updateVisibility()
  }

  func workspaceChanged() {
    if autoHideEnabled { updateVisibility(workspaceChanged: true) }
  }

  private func updateVisibility(workspaceChanged: Bool = false) {
    let wasHidden = autoHide.hidden
    autoHide.update(
      enabled: autoHideEnabled, pointer: NSEvent.mouseLocation, frame: frame,
      heldOpen: showingMenu || isPinned(), now: ProcessInfo.processInfo.systemUptime,
      workspaceChanged: workspaceChanged, menuBar: showingMenu ? nil : menuBar,
      fullScreen: fullScreen)
    guard autoHide.hidden != wasHidden else { return }
    if autoHide.hidden { dismiss() }
    ignoresMouseEvents = autoHide.hidden
    let reduce =
      OrbitaConfig.current.reduceMotion
      || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    NSAnimationContext.runAnimationGroup { context in
      context.duration = reduce ? 0 : 0.12
      animator().alphaValue = autoHide.hidden ? 0 : 1
    }
  }

  func contextMenu() -> NSMenu {
    let menu = NSMenu()
    let hide = menu.addItem(
      withTitle: tr("Auto-hide", "Ocultar automaticamente"),
      action: #selector(toggleAutoHide), keyEquivalent: "")
    hide.target = self
    hide.state = autoHideEnabled ? .on : .off
    menu.addItem(.separator())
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
    showingMenu = true
    defer { showingMenu = false }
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
  let music = Music()
  let devin = Devin()
  var outside: Any?
  var geometry: CGSize = .zero
  var signals: [DispatchSourceSignal] = []
  func applicationWillTerminate(_ notification: Notification) {
    devin.stop()
    music.stop()
    spaces.stop()
  }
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
    panel.isPinned = { [weak self] in self?.drawer.state.pinned == true }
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
    spaces.focusChanged = { [weak self] in self?.panel.workspaceChanged() }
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
    music.start()
    devin.start()
    panel.startTracking(
      autoHideEnabled: OrbitaConfig.current.autoHide(arguments: CommandLine.arguments))
  }
  func applicationDidChangeScreenParameters(_ notification: Notification) {
    if panel != nil { layout() }
  }
  func layout() {
    guard let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.main
    else { return }
    let h = max(38, screen.safeAreaInsets.top)
    panel.display = FullScreenDisplay.display(for: screen)
    let y =
      screen.frame.maxY
      - Self.offset(
        CommandLine.arguments, bundled: Bundle.main.bundleURL.pathExtension == "app")
    panel.menuBar =
      y == screen.frame.maxY
      ? CGRect(x: screen.frame.minX, y: y - h, width: screen.frame.width, height: h) : nil
    let left = screen.auxiliaryTopLeftArea?.maxX ?? screen.frame.midX - 105
    let right = screen.auxiliaryTopRightArea?.minX ?? screen.frame.midX + 105
    let gap = right - left + 24
    let rail = CGFloat(spaces.reservedCount) * MapState.slotWidth
    let width = Island.width(rail: rail, gap: gap)
    let size = CGSize(width: gap, height: h)
    if geometry != size {
      geometry = size
      let host = NSHostingView(
        rootView: Island(
          height: h, gap: gap, spaces: spaces, drawer: drawer, samples: samples, metrics: metrics,
          music: music, devin: devin
        ).modifier(BarTheme(config: .current)))
      host.sizingOptions = []
      panel.contentView = host
    }
    let total = h + drawer.reserved
    panel.setFrame(
      NSRect(x: left - 12 - rail - 13, y: y - total, width: width, height: total), display: true)
  }
}
