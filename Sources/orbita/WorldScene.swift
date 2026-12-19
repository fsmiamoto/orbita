import SwiftUI

struct WorldScene {
  let zone: String
  let hour: Int

  func draw(in context: GraphicsContext, size: CGSize) {
    var context = context
    guard size.width > 0, size.height > 0 else { return }
    // Keep the landmarks in proportion as the card widens. Only the sky and water stretch.
    let scale = size.height / 86
    let width = size.width / scale
    context.scaleBy(x: scale, y: scale)
    let card = Path(CGRect(x: 0, y: 0, width: width, height: 86))
    context.fill(card, with: .linearGradient(sky, startPoint: .zero, endPoint: point(0, 64)))

    var scene = context
    let bounds = CGRect(x: -width * 0.83, y: 0, width: width, height: 86)
    scene.translateBy(x: -bounds.minX, y: 0)
    let altitude = CGFloat(abs(hour % 12 - 6)) / 6
    let radius: CGFloat = night ? 4 : 7
    let horizon: CGFloat = zone == ClockComparison.curitiba ? 23 : 39
    let sunX = zone == ClockComparison.curitiba ? max(-56, -width * 0.18) : -23
    let disc = CGRect(
      x: sunX - radius, y: horizon - 6 * altitude - radius,
      width: 2 * radius, height: 2 * radius)
    scene.fill(Path(ellipseIn: disc), with: .color(night ? .white : light))

    switch zone {
    case "Asia/Tokyo": tokyo(&scene, bounds)
    case "America/Sao_Paulo": bridge(&scene, bounds)
    case ClockComparison.curitiba: garden(&scene, bounds)
    default: coast(&scene, bounds)
    }

    // Reserve a quiet field for the caller's white city, time and date labels.
    let shade = Gradient(stops: [
      .init(color: ink.opacity(0.86), location: 0),
      .init(color: ink.opacity(0.70), location: 0.59),
      .init(color: ink.opacity(0), location: 0.88),
    ])
    context.fill(card, with: .linearGradient(shade, startPoint: .zero, endPoint: point(width, 0)))
  }

  private var ink: Color { Color(red: 0.06, green: 0.07, blue: 0.16) }
  private var light: Color { Color(red: 1, green: 0.93, blue: 0.74) }
  private var night: Bool { hour < 6 || hour >= 18 }

  private var sky: Gradient {
    let noonDistance = Double(abs(hour - 12))
    let daylight = max(0, 1 - noonDistance / 6)
    let darkness = max(0, (noonDistance - 6) / 6)
    let zenith = Color(red: 0.32, green: 0.26, blue: 0.58)
      .mix(with: Color(red: 0.12, green: 0.49, blue: 0.77), by: daylight)
      .mix(with: ink, by: darkness)
    let horizon = Color(red: 1, green: 0.62, blue: 0.45)
      .mix(with: Color(red: 0.78, green: 0.93, blue: 0.98), by: daylight)
      .mix(with: Color(red: 0.29, green: 0.32, blue: 0.56), by: darkness)
    return Gradient(colors: [zenith, horizon])
  }

  // Coordinates relative to the landmark's center line, in an 86-point-high scene.
  private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

  private func tokyo(_ context: inout GraphicsContext, _ bounds: CGRect) {
    var fuji = Path()
    fuji.move(to: point(-86, 70))
    fuji.addQuadCurve(to: point(-28, 39), control: point(-47, 62))
    fuji.addLine(to: point(-21, 39))
    fuji.addQuadCurve(to: point(32, 70), control: point(-4, 61))
    context.fill(fuji, with: .color(ink.opacity(0.52)))
    var snow = Path()
    snow.addLines([
      point(-39, 50), point(-28, 39), point(-21, 39), point(-11, 50),
      point(-22, 45), point(-25, 51), point(-27, 45),
    ])
    context.fill(snow, with: .color(.white.opacity(0.86)))

    let vermilion = Color(red: 1, green: 0.32, blue: 0.18)
    var tower = Path()
    tower.move(to: point(-14, 71))
    tower.addQuadCurve(to: point(-1, 26), control: point(-3, 55))
    tower.addLine(to: point(1, 26))
    tower.addQuadCurve(to: point(14, 71), control: point(3, 55))
    tower.addLine(to: point(9, 71))
    tower.addQuadCurve(to: point(-9, 71), control: point(0, 43))
    tower.addRect(CGRect(x: -1, y: 9, width: 2, height: 18))
    context.fill(tower, with: .color(vermilion))
    var bands = Path()
    bands.addRect(CGRect(x: -1, y: 14, width: 2, height: 4))
    bands.addRect(CGRect(x: -3, y: 25, width: 6, height: 3))
    bands.addRect(CGRect(x: -6, y: 44, width: 12, height: 4))
    context.fill(bands, with: .color(light))
    var roofs = Path()
    roofs.addLines([
      point(bounds.minX, 86), point(bounds.minX, 67), point(-42, 67), point(-42, 60),
      point(-34, 60), point(-34, 64), point(-19, 64), point(-19, 69), point(16, 69),
      point(16, 55), point(22, 55), point(22, 62), point(bounds.maxX, 62), point(bounds.maxX, 86),
    ])
    context.fill(roofs, with: .color(ink))
  }

  private func bridge(_ context: inout GraphicsContext, _ bounds: CGRect) {
    var bank = Path()
    bank.addLines([
      point(-96, 72), point(-51, 56), point(-34, 56), point(-34, 46),
      point(-26, 46), point(-26, 52), point(-18, 52), point(-18, 60), point(19, 60),
      point(19, 43), point(28, 43), point(28, 49), point(bounds.maxX, 49), point(bounds.maxX, 72),
    ])
    context.fill(bank, with: .color(ink.opacity(0.48)))
    var cables = Path()
    for side: CGFloat in [-1, 1] {
      for index in 0..<5 {
        let step = CGFloat(index)
        cables.move(to: point(side * (9 - step), 16 + step * 3))
        cables.addLine(to: point(side * (43 - step * 7), 60))
      }
    }
    context.stroke(cables, with: .color(night ? light : ink.opacity(0.65)), lineWidth: 0.85)
    var span = Path()
    span.addLines([point(-10, 13), point(10, 72)])
    span.move(to: point(10, 13))
    span.addLine(to: point(-10, 72))
    span.move(to: point(bounds.minX, 72))
    span.addLine(to: point(-48, 61))
    span.addQuadCurve(to: point(48, 61), control: point(0, 58))
    context.stroke(span, with: .color(ink), lineWidth: 3.5)
    let river = CGRect(x: bounds.minX, y: 71, width: bounds.width, height: 15)
    context.fill(Path(river), with: .color(ink.opacity(0.8)))
  }

  // Jardim Botânico: equal cupolas above one continuous barrel roof and arcade.
  private func garden(_ context: inout GraphicsContext, _ bounds: CGRect) {
    let green = Color(red: 0.06, green: 0.34, blue: 0.24)
    let lawn = CGRect(x: bounds.minX, y: 61, width: bounds.width, height: 25)
    context.fill(Path(lawn), with: .color(night ? ink : green))
    let span = min(45, max(24, (bounds.width - 79) / 2))
    context.translateBy(x: min(0, bounds.maxX - span - 4), y: 62)
    let scale = span / 45
    context.scaleBy(x: scale, y: scale)
    let frame = night ? light : Color(red: 0.96, green: 1, blue: 0.97)
    let glass = night ? ink : Color(red: 0.09, green: 0.42, blue: 0.42)
    var house = Path()
    var ribs = Path()
    for x: CGFloat in [-22, 0, 22] {
      house.move(to: point(x - 11, -25))
      house.addArc(
        center: point(x, -36), radius: 11, startAngle: .degrees(180),
        endAngle: .degrees(360), clockwise: false)
      house.addLine(to: point(x + 11, -25))
      house.closeSubpath()
      for dx: CGFloat in [-5.5, 0, 5.5] {
        ribs.move(to: point(x + dx, -25))
        ribs.addLine(to: point(x + dx, -36))
        ribs.addQuadCurve(to: point(x, -47), control: point(x + dx, -45))
      }
    }
    house.move(to: point(-45, 0))
    house.addLine(to: point(-45, -14))
    house.addQuadCurve(to: point(-33, -25), control: point(-44, -25))
    house.addLine(to: point(33, -25))
    house.addQuadCurve(to: point(45, -14), control: point(44, -25))
    house.addLine(to: point(45, 0))
    house.closeSubpath()
    context.fill(
      house,
      with: .linearGradient(
        Gradient(colors: [frame, glass, frame.opacity(0.8), glass]),
        startPoint: point(0, -47), endPoint: point(0, -4)))
    ribs.move(to: point(-33, -36))
    ribs.addLine(to: point(33, -36))
    ribs.move(to: point(-45, -14))
    ribs.addLine(to: point(45, -14))
    for x in stride(from: CGFloat(-40), through: 40, by: 10) {
      ribs.move(to: point(x - 5, 0))
      ribs.addLine(to: point(x - 5, -6))
      ribs.addQuadCurve(to: point(x + 5, -6), control: point(x, -19))
      ribs.addLine(to: point(x + 5, 0))
      ribs.move(to: point(x, -14))
      ribs.addLine(to: point(x * 0.82, -25))
    }
    context.stroke(house, with: .color(frame), lineWidth: 1.25)
    context.stroke(ribs, with: .color(frame.opacity(0.93)), lineWidth: 1)
    context.fill(Path(CGRect(x: -4, y: -8, width: 8, height: 8)), with: .color(night ? light : ink))

    // The walks converge at the fountain. Keep the foreground deep on small cards.
    context.scaleBy(x: 1, y: 1 / scale)
    var walks = Path()
    var beds = Path()
    for side: CGFloat in [-1, 1] {
      walks.addLines([
        point(side * 4, 0), point(side * 10, 0),
        point(side * 48, 24), point(side * 29, 24),
      ])
      beds.addLines([
        point(side * 22, 6), point(side * 44, 6),
        point(side * 60, 11), point(side * 31, 11),
      ])
    }
    beds.addLines([point(-6, 10), point(6, 10), point(25, 24), point(-25, 24)])
    context.fill(walks, with: .color(light.opacity(night ? 0.38 : 0.82)))
    context.opacity = night ? 0.65 : 1
    context.fill(
      beds,
      with: .linearGradient(
        Gradient(colors: [.orange, .red, .pink]),
        startPoint: point(0, 5), endPoint: point(0, 24)))
    context.opacity = 1
    var spray = Path()
    spray.move(to: point(-4, 7))
    spray.addQuadCurve(to: point(4, 7), control: point(0, -5))
    spray.move(to: point(0, 7))
    spray.addLine(to: point(0, -3))
    context.stroke(spray, with: .color(.white.opacity(0.85)), lineWidth: 1.4)
    context.fill(Path(ellipseIn: CGRect(x: -7, y: 6, width: 14, height: 3)), with: .color(.cyan))
  }

  private func coast(_ context: inout GraphicsContext, _ bounds: CGRect) {
    var cape = Path()
    cape.move(to: point(bounds.minX, 61))
    cape.addQuadCurve(to: point(-38, 57), control: point(-59, 36))
    cape.addLine(to: point(-16, 61))
    context.fill(cape, with: .color(ink.opacity(0.48)))
    let sea = CGRect(x: bounds.minX, y: 61, width: bounds.width, height: 25)
    context.fill(Path(sea), with: .color(ink.opacity(0.64)))
    var glints = Path()
    glints.addRect(CGRect(x: -33, y: 64, width: 18, height: 1))
    glints.addRect(CGRect(x: -27, y: 68, width: 11, height: 1))
    glints.addRect(CGRect(x: -29, y: 72, width: 7, height: 1))
    context.fill(glints, with: .color(light.opacity(0.76)))
    var bluff = Path()
    bluff.addLines([
      point(-34, 86), point(-11, 73), point(-7, 57), point(-4, 56),
      point(-2, 35), point(-5, 35), point(0, 30), point(5, 35), point(2, 35),
      point(4, 55), point(15, 52), point(bounds.maxX, 40), point(bounds.maxX, 86),
    ])
    context.fill(bluff, with: .color(ink))
    context.fill(Path(CGRect(x: -2, y: 35, width: 4, height: 4)), with: .color(light))
  }
}
