import Testing

@testable import orbita

@MainActor private func waitForDrawer(until ready: () -> Bool) async throws {
  let deadline = ContinuousClock.now + .seconds(2)
  while !ready() && ContinuousClock.now < deadline {
    try await Task.sleep(for: .milliseconds(10))
  }
}

@Test @MainActor func deliberateHoverAndPinning() async throws {
  let drawer = Drawer()
  let space = Surface.workspace("2")
  let widget = Surface.widget(Widget.wifi)
  drawer.hover(space, true)
  drawer.hover(space, false)
  try await Task.sleep(for: .milliseconds(235))
  #expect(drawer.state == .compact)
  drawer.hover(widget, true)
  try await waitForDrawer { drawer.state == .peek(widget) }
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
  drawer.togglePin(space)
  #expect(drawer.state == .pinned(space))
  drawer.togglePin(space)
  #expect(drawer.state == .compact)
  drawer.hover(space, true)
  drawer.dismiss()
  try await waitForDrawer { drawer.reserved == 0 }
  #expect(drawer.state == .compact && drawer.reserved == 0)
}

@Test @MainActor func workspaceClickCancelsPendingPeekUntilReentry() async throws {
  let drawer = Drawer()
  let space = Surface.workspace("Term")
  drawer.hover(space, true)
  drawer.click(space)
  #expect(drawer.state == .compact)
  drawer.hover(space, true)
  try await Task.sleep(for: .milliseconds(250))
  #expect(drawer.state == .compact && drawer.reserved == 0)

  drawer.hover(space, false)
  drawer.hover(space, true)
  try await waitForDrawer { drawer.state == .peek(space) }
  #expect(drawer.state == .peek(space))
  drawer.click(space)
  #expect(drawer.state == .compact)
  drawer.hover(space, true)
  try await waitForDrawer { drawer.reserved == 0 }
  #expect(drawer.state == .compact && drawer.reserved == 0)
}

@Test @MainActor func workspaceClickDismissesPinnedPanel() {
  let drawer = Drawer()
  let space = Surface.workspace("Term")
  drawer.click(.widget(.wifi))
  #expect(drawer.state == .pinned(.widget(.wifi)))
  drawer.click(space)
  #expect(drawer.state == .compact)
  drawer.togglePin(space)
  #expect(drawer.state == .pinned(space))
  drawer.click(.workspace("Mail"))
  #expect(drawer.state == .compact)
}

@Test @MainActor func disconnectCancelsWorkspaceIntentOnly() async throws {
  let drawer = Drawer()
  let space = Surface.workspace("Term")
  drawer.hover(space, true)
  drawer.reconcile(MapState())
  try await Task.sleep(for: .milliseconds(250))
  #expect(drawer.state == .compact)
  drawer.togglePin(space)
  drawer.reconcile(MapState(names: ["Mail"], focus: "Mail", online: true))
  #expect(drawer.state == .compact)
  drawer.click(.widget(.battery))
  drawer.reconcile(MapState())
  #expect(drawer.state == .pinned(.widget(.battery)))
}
