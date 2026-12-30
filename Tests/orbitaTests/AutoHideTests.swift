import Foundation
import Testing

@testable import orbita

private let bar = CGRect(x: -600, y: 762, width: 400, height: 38)
private let outside = CGPoint(x: bar.midX, y: bar.minY - 1)
private let inside = CGPoint(x: bar.midX, y: bar.midY)

private let menuBar = CGRect(x: -800, y: 776, width: 800, height: 24)
private let topEdge = CGPoint(x: bar.midX, y: menuBar.maxY)
private let belowMenu = CGPoint(x: bar.midX, y: menuBar.minY - 1)

extension AutoHide {
  fileprivate mutating func move(
    to point: CGPoint, at time: TimeInterval, enabled: Bool = true, menuBar: CGRect? = nil
  ) {
    update(
      enabled: enabled, pointer: point, frame: bar, heldOpen: false, now: time, menuBar: menuBar)
  }
}

@Test(arguments: [menuBar.minX + 1, bar.midX, menuBar.maxX - 1])
func edgeDwellYieldsAcrossScreenEvenWithAutoHideDisabled(x: CGFloat) {
  var hide = AutoHide()
  let edge = CGPoint(x: x, y: menuBar.maxY)
  hide.move(to: edge, at: 0, enabled: false, menuBar: menuBar)
  hide.move(to: edge, at: 0.29, enabled: false, menuBar: menuBar)
  #expect(!hide.hidden)
  hide.move(to: edge, at: 0.3, enabled: false, menuBar: menuBar)
  #expect(hide.hidden)
  hide.move(to: inside, at: 1, enabled: false, menuBar: menuBar)
  #expect(hide.hidden)
  hide.move(to: belowMenu, at: 2, enabled: false, menuBar: menuBar)
  #expect(!hide.hidden)
}

@Test func leavingTopEdgeWithinMenuBarRestartsDwell() {
  var hide = AutoHide()
  hide.move(to: topEdge, at: 0, enabled: false, menuBar: menuBar)
  hide.move(to: inside, at: 0.2, enabled: false, menuBar: menuBar)
  hide.move(to: inside, at: 0.6, enabled: false, menuBar: menuBar)
  #expect(!hide.hidden)
  hide.move(to: topEdge, at: 1, enabled: false, menuBar: menuBar)
  hide.move(to: topEdge, at: 1.2, enabled: false, menuBar: menuBar)
  #expect(!hide.hidden)
  hide.move(to: topEdge, at: 1.31, enabled: false, menuBar: menuBar)
  #expect(hide.hidden)
}

@Test func missingMenuBarDisablesEdgeDwell() {
  var hide = AutoHide()
  hide.move(to: topEdge, at: 0)
  hide.move(to: topEdge, at: 1)
  #expect(!hide.hidden)
}

@Test(arguments: [false, true])
func fullScreenHidesUntilHoverThenRestoresPreference(enabled: Bool) {
  var hide = AutoHide()
  func move(
    _ point: CGPoint, at time: TimeInterval, pinned: Bool = false, switchSpace: Bool = false
  ) {
    hide.update(
      enabled: enabled, pointer: point, frame: bar, heldOpen: pinned, now: time,
      workspaceChanged: switchSpace, fullScreen: true)
  }
  hide.update(
    enabled: enabled, pointer: outside, frame: bar, heldOpen: true, now: 0, workspaceChanged: true)
  move(outside, at: 0.1, pinned: true)
  #expect(hide.hidden)
  move(outside, at: 0.2, switchSpace: true)
  #expect(hide.hidden)
  move(inside, at: 0.3)
  #expect(!hide.hidden)
  move(outside, at: 0.4, pinned: true)
  move(outside, at: 1, pinned: true)
  #expect(!hide.hidden)
  move(outside, at: 1.1)
  move(outside, at: 1.4)
  #expect(!hide.hidden)
  move(outside, at: 1.6)
  #expect(hide.hidden)
  hide.move(to: outside, at: 2, enabled: enabled)
  #expect(hide.hidden == enabled)
}

@Test func fullScreenKeepsCenterHoverAndYieldsAtTheSides() {
  var hide = AutoHide()
  func move(_ point: CGPoint, _ time: TimeInterval) {
    hide.update(
      enabled: false, pointer: point, frame: bar, heldOpen: false, now: time, menuBar: menuBar,
      fullScreen: true)
  }
  move(outside, 0)
  move(topEdge, 1)
  move(topEdge, 2)
  #expect(!hide.hidden)
  let side = CGPoint(x: menuBar.minX + 10, y: menuBar.maxY)
  move(side, 3)
  move(side, 3.31)
  #expect(hide.hidden)
  move(topEdge, 4)
  #expect(hide.hidden)
  move(outside, 5)
  move(inside, 6)
  #expect(!hide.hidden)
}

@Test func autoHideRevealsAtEdgeThenYieldsUntilMenuExit() {
  var hide = AutoHide()
  hide.move(to: outside, at: 0, menuBar: menuBar)
  hide.move(to: outside, at: 0.5, menuBar: menuBar)
  #expect(hide.hidden)
  hide.move(to: topEdge, at: 1, menuBar: menuBar)
  #expect(!hide.hidden)
  hide.move(to: topEdge, at: 1.31, menuBar: menuBar)
  #expect(hide.hidden)
  hide.move(to: topEdge, at: 2, menuBar: menuBar)
  #expect(hide.hidden)
  hide.move(to: CGPoint(x: menuBar.minX + 1, y: menuBar.midY), at: 3, menuBar: menuBar)
  #expect(hide.hidden)
  hide.move(to: topEdge, at: 4, menuBar: menuBar)
  #expect(hide.hidden)
  hide.move(to: belowMenu, at: 5, menuBar: menuBar)
  #expect(!hide.hidden)
}

@Test func workspaceSwitchRevealsBarAndRestartsCountdown() {
  var hide = AutoHide()
  hide.move(to: outside, at: 0)
  hide.move(to: outside, at: 0.5)
  #expect(hide.hidden)
  for switchTime in [1.0, 2.0] {
    hide.update(
      enabled: true, pointer: outside, frame: bar, heldOpen: false, now: switchTime,
      workspaceChanged: true)
    #expect(!hide.hidden)
    hide.move(to: outside, at: switchTime + 0.9)
    #expect(!hide.hidden)
  }
  hide.move(to: outside, at: 3.6)
  #expect(hide.hidden)
}

@Test func autoHideWaitsForContinuousAbsence() {
  var hide = AutoHide()
  #expect(!hide.hidden)
  hide.move(to: outside, at: 0)
  hide.move(to: outside, at: 0.35)
  #expect(!hide.hidden)
  hide.move(to: inside, at: 0.38)
  hide.move(to: outside, at: 0.5)
  #expect(!hide.hidden)
  hide.move(to: outside, at: 1)
  #expect(hide.hidden)
}

@Test(arguments: [0, 9])
func autoHideRevealsOnlyAtTopEdge(inset: Int) {
  var hide = AutoHide()
  hide.move(to: outside, at: 0)
  hide.move(to: outside, at: 0.5)
  #expect(hide.hidden)
  let beside = CGPoint(x: bar.maxX + 1, y: bar.maxY - 1)
  hide.move(to: beside, at: 1)
  hide.move(to: inside, at: 2)
  #expect(hide.hidden)
  let edge = CGPoint(x: bar.midX, y: bar.maxY - CGFloat(inset))
  hide.move(to: edge, at: 3)
  #expect(!hide.hidden)
  hide.move(to: inside, at: 4)
  #expect(!hide.hidden)
}

@Test(arguments: [(false, false), (true, true)])
func disablingAutoHideOrHoldingOpenResetsDelay(enabled: Bool, heldOpen: Bool) {
  var hide = AutoHide()
  hide.move(to: outside, at: 0)
  hide.move(to: outside, at: 0.5)
  #expect(hide.hidden)
  hide.update(enabled: enabled, pointer: outside, frame: bar, heldOpen: heldOpen, now: 1)
  #expect(!hide.hidden)
  hide.move(to: outside, at: 2)
  #expect(!hide.hidden)
  hide.move(to: outside, at: 2.5)
  #expect(hide.hidden)
}
