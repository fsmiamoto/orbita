import Foundation
import Testing

@testable import orbita

@Test func fullScreenMatchesDisplayAndNotchInsets() {
  let bounds = CGRect(x: -1710, y: 200, width: 1710, height: 1112)
  let display = FullScreenDisplay(bounds: bounds, safeAreaTop: 38)
  #expect(display.isFilled(by: bounds))
  for inset in [38.0, 39.0] {
    let window = bounds.divided(atDistance: inset, from: .minYEdge).remainder
    #expect(display.isFilled(by: window))
    #expect(!FullScreenDisplay(bounds: bounds, safeAreaTop: 0).isFilled(by: window))
  }
  #expect(!display.isFilled(by: bounds.offsetBy(dx: bounds.width, dy: 0)))
  #expect(!display.isFilled(by: bounds.insetBy(dx: 15, dy: 15)))
  #expect(!display.isFilled(by: bounds.divided(atDistance: 50, from: .maxYEdge).remainder))
}
