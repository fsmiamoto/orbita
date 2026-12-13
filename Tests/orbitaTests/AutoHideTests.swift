import Foundation
import Testing

@testable import orbita

private let bar = CGRect(x: -600, y: 762, width: 400, height: 38)
private let outside = CGPoint(x: bar.midX, y: bar.minY - 1)
private let inside = CGPoint(x: bar.midX, y: bar.midY)

extension AutoHide {
  fileprivate mutating func move(to point: CGPoint, at time: TimeInterval) {
    update(enabled: true, pointer: point, frame: bar, heldOpen: false, now: time)
  }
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
