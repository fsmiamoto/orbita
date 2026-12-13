import Foundation

struct Glide {
  struct Frame: Equatable {
    var center: Double
    var width = 29.0
  }
  private struct Step {
    let start: TimeInterval
    let distance: Double
  }
  private var steps: [Step] = []
  private var destination: Double
  private(set) var start: TimeInterval = 0
  static let duration = 0.18

  init(_ center: Double) { destination = center }

  mutating func move(to center: Double, at time: TimeInterval, reduced: Bool) {
    steps.removeAll { reduced || time - $0.start >= Self.duration }
    if !reduced && center != destination {
      steps.append(Step(start: time, distance: center - destination))
    }
    start = time
    destination = center
  }

  func sample(_ time: TimeInterval) -> Frame {
    // Superpose short ease curves rather than restarting from rest. Each new
    // step adds zero initial velocity, including when the direction reverses.
    var center = destination
    var remaining = 1.0
    for step in steps.reversed() {
      let t = max(0, (time - step.start) / Self.duration)
      guard t < 1 else { break }
      let u = 1 - t
      center -= step.distance * (1 + 3 * t) * u * u * u
      // Each pulse uses only the unused portion of the 7 pt stretch budget.
      let pulse = 16 * t * t * u * u
      remaining *= 1 - min(abs(step.distance) * 0.11 / 7, 1) * pulse
    }
    return Frame(center: center, width: 29 + 7 * (1 - remaining))
  }
}
