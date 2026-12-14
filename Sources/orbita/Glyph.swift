import SwiftUI

struct Glyph: View {
  let name: String

  enum Mark: Equatable {
    case svg(NSImage)
    case symbol(String)
    case initial(String)

    static func resolve(
      _ name: String, symbols: [String: String], svgs: [String: NSImage] = [:]
    ) -> Self {
      if let image = svgs[name] { return .svg(image) }
      if let symbol = symbols[name] { return .symbol(symbol) }
      return .initial(String(name.prefix(1)).uppercased())
    }
  }

  var body: some View {
    Group {
      switch Mark.resolve(name, symbols: customSymbols, svgs: customSVGs) {
      case .svg(let image):
        Image(nsImage: image).renderingMode(.template).resizable().scaledToFit()
          .frame(width: 18, height: 18)
      case .symbol(let symbol):
        Image(systemName: symbol).font(.system(size: 15, weight: .medium))
      case .initial(let letter):
        Text(letter).font(.system(size: 14, weight: .semibold, design: .rounded))
      }
    }.frame(width: MapState.slotWidth, height: 28)
  }
}
