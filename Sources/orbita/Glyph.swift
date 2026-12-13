import SwiftUI

struct Glyph: View {
  let name: String

  enum Mark: Equatable {
    case compass, envelope, note, terminal, star, sparkle, conversation, code, orbit, issue, hash,
      calendar
    case svg(NSImage)
    case symbol(String)
    case initial(String)

    static func resolve(_ name: String, overrides: [String: String], svgs: [String: NSImage] = [:]) -> Self {
      if let image = svgs[name] { return .svg(image) }
      if let symbol = overrides[name] { return .symbol(symbol) }
      switch name {
      case "2", "Brave": return .compass
      case "Mail": return .envelope
      case "Notes": return .note
      case "Term": return .terminal
      case "GitHub": return .code
      case "Grok": return .orbit
      case "Jira": return .issue
      case "Slack": return .hash
      case "Cal": return .calendar
      case "Anki": return .star
      case "ChatGPT": return .sparkle
      case "WhatsApp": return .conversation
      default: return .initial(String(name.prefix(1)).uppercased())
      }
    }
  }

  var body: some View {
    let mark = Mark.resolve(name, overrides: customSymbols, svgs: customSVGs)
    Group {
      switch mark {
      case .svg(let image):
        Image(nsImage: image).renderingMode(.template).resizable().scaledToFit()
          .frame(width: 18, height: 18)
      case .symbol(let symbol):
        Image(systemName: symbol).font(.system(size: 15, weight: .medium))
      case .initial(let letter):
        Text(letter).font(.system(size: 14, weight: .semibold, design: .rounded))
      default:
        mark.outline.stroke(style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
          .overlay { if mark == .compass { Mark.needle.fill() } }
          .frame(width: 18, height: 18)
      }
    }.frame(width: 33, height: 28)
  }
}

// Draw on Traço's 24-unit grid. The rail supplies both foreground colors.
extension Glyph.Mark {
  private static let scale = CGAffineTransform(scaleX: 0.75, y: 0.75)
  fileprivate static let needle = Path { p in
    p.move(to: CGPoint(x: 16, y: 8))
    p.addLine(to: CGPoint(x: 13.3, y: 13.3))
    p.addLine(to: CGPoint(x: 8, y: 16))
    p.addLine(to: CGPoint(x: 10.7, y: 10.7))
    p.closeSubpath()
  }.applying(scale)

  var outline: Path {
    var p = Path()
    func move(_ x: CGFloat, _ y: CGFloat) { p.move(to: CGPoint(x: x, y: y)) }
    func line(_ x: CGFloat, _ y: CGFloat) { p.addLine(to: CGPoint(x: x, y: y)) }
    func quad(_ cx: CGFloat, _ cy: CGFloat, _ x: CGFloat, _ y: CGFloat) {
      p.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: cx, y: cy))
    }
    switch self {
    case .compass:
      p.addEllipse(in: CGRect(x: 3, y: 3, width: 18, height: 18))
      p = p.applying(Self.scale)
      p.addPath(Self.needle)
      return p
    case .envelope:
      p.addRoundedRect(
        in: CGRect(x: 2, y: 4.5, width: 20, height: 15), cornerSize: CGSize(width: 3.5, height: 3.5)
      )
      move(3, 7)
      line(11, 13)
      quad(12, 13.7, 13, 13)
      line(21, 7)
    case .note:
      move(6, 3)
      line(18, 3)
      quad(20, 3, 20, 5)
      line(20, 16)
      line(15, 21)
      line(6, 21)
      quad(4, 21, 4, 19)
      line(4, 5)
      quad(4, 3, 6, 3)
      p.closeSubpath()
      move(8, 8)
      line(16, 8)
      move(8, 12)
      line(14, 12)
      move(15, 21)
      line(15, 17)
      quad(15, 16, 16, 16)
      line(20, 16)
    case .terminal:
      p.addRoundedRect(
        in: CGRect(x: 2, y: 4, width: 20, height: 16), cornerSize: CGSize(width: 3.5, height: 3.5))
      move(6.5, 9)
      line(9.5, 12)
      line(6.5, 15)
      move(12.5, 15)
      line(17, 15)
    case .star:
      move(12, 2)
      line(15, 8)
      line(22, 9)
      line(17, 14)
      line(18, 21)
      line(12, 18)
      line(6, 21)
      line(7, 14)
      line(2, 9)
      line(9, 8)
      p.closeSubpath()
    case .sparkle:
      move(10, 4)
      quad(11, 13, 19, 13)
      quad(11, 14, 10, 22)
      quad(9, 14, 2, 13)
      quad(9, 12, 10, 4)
      p.closeSubpath()
      move(19, 2)
      line(19, 8)
      move(16, 5)
      line(22, 5)
    case .conversation:
      p.addArc(
        center: CGPoint(x: 11.2, y: 11.6), radius: 9, startAngle: .degrees(143.13),
        endAngle: .degrees(110.82), clockwise: false)
      line(2, 22)
      p.closeSubpath()
      move(8, 9)
      quad(10, 15, 15, 16)
    case .code:
      move(7, 6)
      line(2, 12)
      line(7, 18)
      move(17, 6)
      line(22, 12)
      line(17, 18)
      move(14, 3)
      line(10, 21)
    case .orbit:
      p.addEllipse(in: CGRect(x: 4, y: 4, width: 16, height: 16))
      move(2, 22)
      line(22, 2)
    case .issue:
      move(12, 2)
      line(22, 12)
      line(12, 22)
      line(2, 12)
      p.closeSubpath()
      move(8, 12)
      line(11, 15)
      line(16, 10)
    case .hash:
      move(10, 3)
      line(6, 21)
      move(18, 3)
      line(14, 21)
      move(4, 8)
      line(22, 8)
      move(2, 16)
      line(20, 16)
    case .calendar:
      p.addRoundedRect(
        in: CGRect(x: 3, y: 5, width: 18, height: 16), cornerSize: CGSize(width: 3, height: 3))
      move(3, 10)
      line(21, 10)
      move(8, 3)
      line(8, 7)
      move(16, 3)
      line(16, 7)
    case .svg, .symbol, .initial: break
    }
    return p.applying(Self.scale)
  }
}
