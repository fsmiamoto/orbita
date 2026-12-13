import Testing

@testable import orbita

@Test @MainActor func launchPosition() {
  #expect(App.offset([], bundled: true) == 0)
  #expect(App.offset(["--preview"], bundled: true) == 54)
  #expect(App.offset([], bundled: false) == 54)
  #expect(App.offset(["--live"], bundled: false) == 0)
}
@Test func glideReversals() {
  var glide = Glide(16.5)
  for (t, x) in [(1.0, 115.5), (1.04, 49.5), (1.08, 82.5), (1.11, 16.5)] {
    let before = glide.sample(t)
    glide.move(to: x, at: t, reduced: false)
    #expect(glide.sample(t) == before)
    #expect(glide.sample(t + 0.03).width > 29)
  }
  #expect(glide.sample(1.30) == Glide.Frame(center: 16.5))
  glide.move(to: 115.5, at: 2, reduced: true)
  #expect(glide.sample(2) == Glide.Frame(center: 115.5))
}
@Test func occupancy() {
  var map = MapState()
  map.reconcile("2|false\nMail|true") { nil }
  #expect(map.names == ["2", "Mail"] && map.index == 1)
  map.reconcile("Mail|false") { "1|false\n2|false\n3|true\nMail|false" }
  #expect(map.names == ["3", "Mail"] && map.focus == "3")
  map.reconcile(nil) { nil }
  #expect(!map.online && map.focus == "3")
  map.reconcile("Notes|true") { nil }
  #expect(map.online && map.names == ["Notes"])
}

@Test func boundedReadout() {
  let start = ContinuousClock.now
  #expect(command("/bin/sh", ["-c", "sleep 1 & exit 0"], timeout: 0.12) == nil)
  #expect(start.duration(to: .now) < .milliseconds(800))
  #expect(command("/bin/echo", ["ok"]) == "ok")
}

// Hold each reply until the test has delivered overlapping events on MainActor.
private actor DelayedMaps {
  private var reply: CheckedContinuation<MapState, Never>?
  func fetch() async -> MapState { await withCheckedContinuation { reply = $0 } }
  func finish(_ state: MapState) async {
    while reply == nil { await Task.yield() }
    reply?.resume(returning: state)
    reply = nil
  }
}

@Test @MainActor func onlyWorkspaceSwitchesNotifyFocusChanges() async {
  let replies = DelayedMaps()
  let spaces = Spaces { _ in await replies.fetch() }
  var changes = 0
  spaces.focusChanged = { changes += 1 }
  func refresh(_ names: [String], focus: String) async {
    let task = spaces.refresh()
    await replies.finish(MapState(names: names, focus: focus, online: true))
    await task?.value
  }

  await refresh(["A", "B"], focus: "A")
  #expect(changes == 0)
  spaces.focused("B")
  #expect(changes == 1)
  spaces.focused("B")
  await refresh(["A", "B", "C"], focus: "B")
  #expect(changes == 1)
  await refresh(["A", "B", "C"], focus: "C")
  #expect(changes == 2)
}

@Test @MainActor func overlappingRefresh() async {
  let replies = DelayedMaps()
  let spaces = Spaces { _ in await replies.fetch() }
  let a = MapState(names: ["A", "B"], focus: "A", online: true)
  let b = MapState(names: a.names, focus: "B", online: true)
  let first = spaces.refresh()
  await replies.finish(a)
  await first?.value
  let slow = spaces.refresh()
  spaces.refresh()
  await replies.finish(b)
  await slow?.value
  #expect(spaces.map == b)
  spaces.focused("A")
  await replies.finish(b)
  while spaces.refreshInFlight { await Task.yield() }
  #expect(spaces.map == a)
  let failing = spaces.refresh()
  spaces.refresh()
  await replies.finish(MapState())
  await failing?.value
  #expect(!spaces.map.online && spaces.map.names == a.names)
  await replies.finish(b)
  while spaces.refreshInFlight { await Task.yield() }
  #expect(spaces.map == b)
}

@Test @MainActor func emptyTileDepartureHasOneDestination() async {
  for (empty, target) in [("3", "1"), ("1", "3")] {
    var initial = MapState()
    initial.reconcile("2|false\n\(target)|false") {
      ["1", "2", "3"].map { "\($0)|\($0 == empty)" }.joined(separator: "\n")
    }
    let replies = DelayedMaps()
    let spaces = Spaces { _ in await replies.fetch() }
    let start = spaces.refresh()
    await replies.finish(initial)
    await start?.value
    let stale = spaces.refresh()
    spaces.focused(target)
    #expect(spaces.map == initial)
    await replies.finish(initial)
    await stale?.value
    #expect(spaces.map == initial)
    let fresh = spaces.refresh()
    let final = MapState(names: initial.names.filter { $0 != empty }, focus: target, online: true)
    await replies.finish(final)
    await fresh?.value
    #expect(spaces.map == final)
    #expect(spaces.reservedCount == 3)
  }
}

@Test @MainActor func occupiedBeforeDepartureAndShrinkCancellation() async throws {
  let replies = DelayedMaps()
  let spaces = Spaces { _ in await replies.fetch() }
  func deliver(_ state: MapState) async {
    let refresh = spaces.refresh()
    await replies.finish(state)
    await refresh?.value
  }
  let empty = MapState(names: ["1", "2", "3"], focus: "3", online: true, emptyFocus: true)
  let full = MapState(names: empty.names, focus: "1", online: true)
  await deliver(empty)
  spaces.focused("1")
  #expect(spaces.map == empty)
  await deliver(full)
  #expect(spaces.map == full)
  await deliver(MapState(names: ["1", "2"], focus: "1", online: true))
  #expect(spaces.reservedCount == 3)
  await deliver(full)
  try await Task.sleep(for: .milliseconds(300))
  #expect(spaces.reservedCount == 3)
}

@Test func adjacentEmptyWorkspaceKeepsOtherSlotsAnchored() {
  var map = MapState()
  map.reconcile("1|true\nMail|false") { nil }
  let start = map
  #expect(start.target == 49.5)
  map.reconcile("1|false\nMail|false") { "1|false\n2|true\nMail|false" }
  #expect(map.emptyFocus && map.target == start.target)
  #expect(map.railWidth == start.railWidth + 33)
  #expect(map.slots.map(\.id) == ["1", "2", "Mail"])
  #expect(map.slots.map(\.offset) == [66, 33, 0])
  map.reconcile("1|true\nMail|false") { nil }
  #expect(map == start)
  #expect(map.slots.map(\.offset) == [33, 0])

  map.reconcile("1|true\n2|false\nMail|false") { nil }
  let occupied = map
  map.reconcile("1|false\n2|true\nMail|false") { nil }
  #expect(map.target == occupied.target - 33)
  #expect(map.slots.map(\.offset) == occupied.slots.map(\.offset))
}
