import SwiftUI
import Testing

@testable import orbita

@Test func workspaceMarks() {
  let expected: [String: Glyph.Mark] = [
    "Brave": .compass, "Mail": .envelope, "Notes": .note,
    "GitHub": .code, "Grok": .orbit, "Jira": .issue, "Slack": .hash, "Cal": .calendar,
    "Term": .terminal, "Anki": .star, "ChatGPT": .sparkle, "WhatsApp": .conversation,
  ]
  for (name, mark) in expected {
    #expect(Glyph.Mark.resolve(name, overrides: [:]) == mark)
    let bounds = mark.outline.strokedPath(
      StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round)
    ).boundingRect
    #expect(CGRect(x: 0, y: 0, width: 18, height: 18).contains(bounds))
    #expect(bounds.width >= 13 && bounds.height >= 12)
    #expect(abs(bounds.midX - 9) < 1 && abs(bounds.midY - 9) < 1)
  }
}

@Test func exactOverridesAndFallback() {
  let overrides = ["Term": "terminal.fill", "Work": "briefcase"]
  #expect(Glyph.Mark.resolve("Term", overrides: overrides) == .symbol("terminal.fill"))
  #expect(Glyph.Mark.resolve("Work", overrides: overrides) == .symbol("briefcase"))
  #expect(Glyph.Mark.resolve("term", overrides: overrides) == .initial("T"))
  #expect(Glyph.Mark.resolve("2", overrides: overrides) == .initial("2"))
  #expect(Glyph.Mark.resolve("3", overrides: overrides) == .initial("3"))
  #expect(Glyph.Mark.resolve("👩‍💻 Dev", overrides: overrides) == .initial("👩‍💻"))
}

@Test func glidePreservesVelocityAndBounds() {
  var glide = Glide(16.5)
  let dt = 0.000001
  for (time, target) in [(1.0, 214.5), (1.045, 49.5), (1.083, 181.5), (1.11, 16.5)] {
    let before = glide.sample(time - dt)
    let current = glide.sample(time)
    glide.move(to: target, at: time, reduced: false)
    #expect(glide.sample(time) == current)
    let after = glide.sample(time + dt)
    for key in [\Glide.Frame.center, \.width] {
      let incoming = (current[keyPath: key] - before[keyPath: key]) / dt
      let outgoing = (after[keyPath: key] - current[keyPath: key]) / dt
      #expect(abs(incoming - outgoing) < 0.2)
    }
    for ms in 0...181 {
      let frame = glide.sample(time + Double(ms) / 1000)
      #expect((16.5...214.5).contains(frame.center))
      #expect((29...36).contains(frame.width))
    }
  }
  #expect(glide.sample(1.30) == Glide.Frame(center: 16.5))
}

@Test func glideReversesThenStopsImmediatelyWithReducedMotion() {
  var glide = Glide(16.5)
  glide.move(to: 214.5, at: 1, reduced: false)
  glide.move(to: 16.5, at: 1.05, reduced: false)
  #expect(glide.sample(1.06).center > glide.sample(1.05).center)
  #expect(glide.sample(1.11).center < glide.sample(1.10).center)
  glide.move(to: 82.5, at: 1.12, reduced: true)
  #expect(glide.sample(1.12) == Glide.Frame(center: 82.5))
  #expect(glide.sample(1.17) == Glide.Frame(center: 82.5))
}

@Test @MainActor func svgPrecedence() {
  let sf = symbols(["Term": "terminal.fill", "Notes": "not.a.real.symbol"])
  let image = NSImage(size: NSSize(width: 18, height: 18))
  let icons = ["Term": image]
  #expect(Glyph.Mark.resolve("Term", overrides: sf, svgs: icons) == .svg(image))
  #expect(Glyph.Mark.resolve("term", overrides: sf, svgs: icons) == .initial("T"))
  #expect(Glyph.Mark.resolve("Term", overrides: sf) == .symbol("terminal.fill"))
  #expect(Glyph.Mark.resolve("Notes", overrides: sf) == .note)
}
