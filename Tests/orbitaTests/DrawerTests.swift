import Testing

@testable import orbita

@Test @MainActor func deliberateHoverAndPinning() async throws {
  let drawer = Drawer()
  let space = Surface.workspace("2")
  let widget = Surface.widget(Widget.wifi)
  drawer.hover(space, true)
  drawer.hover(space, false)
  try await Task.sleep(for: .milliseconds(235))
  #expect(drawer.state == .compact)
  drawer.hover(widget, true)
  try await Task.sleep(for: .milliseconds(235))
  #expect(drawer.state == .peek(widget) && drawer.reserved == 44)
  drawer.island(false)
  drawer.island(true)
  try await Task.sleep(for: .milliseconds(160))
  #expect(drawer.state == .peek(widget))
  drawer.click(widget)
  drawer.hover(space, true)
  drawer.island(false)
  try await Task.sleep(for: .milliseconds(230))
  #expect(drawer.state == .pinned(widget) && drawer.reserved == 174)
  drawer.click(space)
  #expect(drawer.state == .pinned(space))
  drawer.click(space)
  #expect(drawer.state == .compact)
  drawer.hover(space, true)
  drawer.dismiss()
  try await Task.sleep(for: .milliseconds(300))
  #expect(drawer.state == .compact && drawer.reserved == 0)
}

@Test @MainActor func disconnectCancelsWorkspaceIntentOnly() async throws {
  let drawer = Drawer()
  let space = Surface.workspace("Term")
  drawer.hover(space, true)
  drawer.reconcile(MapState())
  try await Task.sleep(for: .milliseconds(250))
  #expect(drawer.state == .compact)
  drawer.click(space)
  drawer.reconcile(MapState(names: ["Mail"], focus: "Mail", online: true))
  #expect(drawer.state == .compact)
  drawer.click(.widget(.battery))
  drawer.reconcile(MapState())
  #expect(drawer.state == .pinned(.widget(.battery)))
}
