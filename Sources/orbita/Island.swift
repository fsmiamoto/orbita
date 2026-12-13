import SwiftUI

struct Accent {
  let color: Color
  let foreground: Color

  init(rgb: UInt32?) {
    guard let rgb else {
      color = Color(red: 0.776, green: 0.706, blue: 1)
      foreground = Color(red: 0.086, green: 0.063, blue: 0.129)
      return
    }
    let resolved = Color.Resolved(
      red: Float((rgb >> 16) & 0xff) / 255, green: Float((rgb >> 8) & 0xff) / 255,
      blue: Float(rgb & 0xff) / 255)
    color = Color(resolved)
    // Pick the higher contrast foreground for the workspace icon and today's date.
    let luminance =
      0.2126 * resolved.linearRed + 0.7152 * resolved.linearGreen + 0.0722 * resolved.linearBlue
    foreground = (luminance + 0.05) / 0.05 > 1.05 / (luminance + 0.05) ? .black : .white
  }
}

let accent = Accent(rgb: OrbitaConfig.current.accent)
let ivory = Color(red: 0.965, green: 0.957, blue: 1)

private let noMotion = OrbitaConfig.current.reduceMotion
@MainActor let customSVGs = LocalSVG.load(OrbitaConfig.current.svgs)
let customSymbols = symbols(OrbitaConfig.current.symbols)
func symbols(_ icons: [String: String]) -> [String: String] {
  return icons.filter { NSImage(systemSymbolName: $0.value, accessibilityDescription: nil) != nil }
}

// NSPanel stays inactive: do not depend on key-window tracking.
struct HoverSurface: NSViewRepresentable {
  let changed: (Bool) -> Void
  final class Area: NSView {
    var changed: (Bool) -> Void = { _ in }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func mouseEntered(with event: NSEvent) { changed(true) }
    override func mouseExited(with event: NSEvent) { changed(false) }
  }
  func makeNSView(context: Context) -> Area {
    let area = Area()
    area.addTrackingArea(
      NSTrackingArea(
        rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: area))
    return area
  }
  func updateNSView(_ view: Area, context: Context) { view.changed = changed }
}

struct Touch: ButtonStyle {
  @State private var over = false
  @Environment(\.accessibilityReduceMotion) var systemReduce
  private var reduce: Bool { systemReduce || noMotion }
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .background(
        .white.opacity(configuration.isPressed ? 0.23 : over ? 0.13 : 0),
        in: RoundedRectangle(cornerRadius: 8)
      )
      .scaleEffect(configuration.isPressed && !reduce ? 0.92 : 1)
      .animation(reduce ? nil : .easeOut(duration: 0.10), value: over)
      .animation(reduce ? nil : .easeOut(duration: 0.08), value: configuration.isPressed)
      .contentShape(Rectangle()).background(HoverSurface { over = $0 })
  }
}

// Keep one cadence across interruptions and sample elapsed time, not frame count.
@MainActor private final class RailClock: ObservableObject {
  @Published private(set) var frame: Glide.Frame?
  private var glide: Glide?
  private var timer: DispatchSourceTimer?

  func move(from old: Double, to target: Double, reduced: Bool) {
    guard !reduced else {
      stop()
      return
    }
    let now = CACurrentMediaTime()
    var next = glide ?? Glide(old)
    next.move(to: target, at: now, reduced: false)
    glide = next
    frame = next.sample(now)
    guard timer == nil else { return }
    let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.main
    let interval = 1.0 / Double(max(60, screen?.maximumFramesPerSecond ?? 60))
    let source = DispatchSource.makeTimerSource(flags: .strict, queue: .main)
    source.schedule(deadline: .now() + interval, repeating: interval, leeway: .milliseconds(1))
    source.setEventHandler { [weak self] in self?.tick() }
    timer = source
    source.activate()
  }

  private func tick() {
    guard let glide else { return }
    let time = CACurrentMediaTime()
    if time - glide.start >= Glide.duration { stop() } else { frame = glide.sample(time) }
  }

  func stop() {
    timer?.cancel()
    timer = nil
    glide = nil
    frame = nil
  }
}

// Distance from the notch stays independent of the window's outer edge.
struct Rail: View {
  let target: Double
  let names: [String]
  let drawer: Drawer
  let online: Bool
  let select: (String) -> Void
  @StateObject private var clock = RailClock()
  @Environment(\.accessibilityReduceMotion) private var systemReduce
  private var reduce: Bool { systemReduce || noMotion }

  var body: some View {
    rail(clock.frame ?? Glide.Frame(center: target))
      .onChange(of: target) { old, new in
        clock.move(from: old, to: new, reduced: reduce)
      }
      .onChange(of: reduce) { if reduce { clock.stop() } }
      .onDisappear { clock.stop() }
  }
  private func rail(_ frame: Glide.Frame) -> some View {
    let width = frame.width
    let position = frame.center
    let tile = RoundedRectangle(cornerRadius: 8, style: .continuous)
      .opacity(names.isEmpty ? 0 : 1).frame(width: width, height: 28).offset(
        x: -position + width / 2)
    return ZStack(alignment: .trailing) {
      if names.isEmpty { Image(systemName: "rectangle.slash").frame(width: 33) }
      tile.foregroundStyle(accent.color)
      HStack(spacing: 0) {
        ForEach(names, id: \.self) { name in
          Button {
            if NSEvent.modifierFlags.contains(.option) {
              drawer.togglePin(.workspace(name))
            } else {
              drawer.click(.workspace(name))
              select(name)
            }
          } label: {
            Glyph(name: name)
          }.accessibilityLabel(name)
            .background(HoverSurface { if online { drawer.hover(.workspace(name), $0) } })
        }
      }.foregroundStyle(ivory.opacity(0.87)).buttonStyle(Touch())
      HStack(spacing: 0) {
        ForEach(names, id: \.self) { Glyph(name: $0) }
      }.foregroundStyle(accent.foreground).compositingGroup().mask(alignment: .trailing) { tile }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
  }
}

struct Island: View {
  let height: CGFloat
  let gap: CGFloat
  @ObservedObject var spaces: Spaces
  @ObservedObject var drawer: Drawer
  let samples: Samples
  let metrics: Metrics
  var map: MapState { spaces.map }
  @Environment(\.accessibilityReduceMotion) var systemReduce
  private var reduce: Bool { systemReduce || noMotion }
  var body: some View {
    let x = (Double(max(1, map.names.count - map.index)) - 0.5) * 33
    let state = drawer.state
    VStack(spacing: 0) {
      HStack(spacing: 0) {
        Rail(target: x, names: map.names, drawer: drawer, online: map.online, select: spaces.select)
          .opacity(map.online ? 1 : 0.45)
          .disabled(!map.online)

        Color.clear.frame(width: gap)
        Widgets(data: samples, drawer: drawer)
      }.padding(.horizontal, 13).frame(maxWidth: .infinity, alignment: .trailing).frame(
        height: height)
      ZStack {
        if let item = state.item {
          detail(item, pinned: state.pinned)
            .padding(.horizontal, 24).frame(maxWidth: .infinity).frame(height: state.height)
            .overlay(alignment: .top) { Divider().padding(.horizontal, 20) }
            .allowsHitTesting(state.pinned).id(state).transition(.opacity)
        }
      }.frame(maxWidth: .infinity).frame(height: state.height, alignment: .top).clipped()
    }.foregroundStyle(ivory).preferredColorScheme(.dark)
      .environment(\.locale, appLocale)
      .background(
        .black, in: UnevenRoundedRectangle(bottomLeadingRadius: 18, bottomTrailingRadius: 18)
      )
      .animation(reduce ? nil : .spring(duration: 0.235, bounce: 0), value: state)
      .background(HoverSurface { drawer.island($0) })
      .onChange(of: map) { drawer.reconcile(map) }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
  }
  @ViewBuilder func detail(_ item: Surface, pinned: Bool) -> some View {
    switch item {
    case .widget(.clock): ClockMenu(pinned: pinned)
    case .workspace(let name):
      SpaceContext(name: name, pinned: pinned, dismiss: drawer.dismiss)
    case .widget(.sound): SoundMenu(data: samples, pinned: pinned)
    case .widget(let widget):
      MetricsMenu(item: widget, data: samples, metrics: metrics, pinned: pinned)
    }
  }
}
