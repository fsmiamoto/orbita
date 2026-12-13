import SwiftUI

struct BotGlyph: View {
  var body: some View {
    ZStack {
      RoundedRectangle(cornerRadius: 4).stroke(lineWidth: 1.5).frame(width: 14, height: 12)
      HStack(spacing: 3) {
        Capsule().frame(width: 2, height: 4)
        Capsule().frame(width: 2, height: 4)
      }
      ForEach([-1, 1], id: \.self) { side in
        Capsule().frame(width: 1.5, height: 5).offset(x: 9.5 * CGFloat(side))
      }
      Circle().frame(width: 3, height: 3).offset(y: -9)
    }.offset(y: 1.5).frame(width: 21, height: 20)
  }
}

extension Devin {
  var summary: String {
    guard let count = snapshot?.bots.count else {
      return tr("Open Devin Home", "Abra a página inicial do Devin")
    }
    switch count {
    case 0: return tr("No unread bots", "Nenhum bot com mensagem não lida")
    case 1: return tr("1 unread bot", "1 bot com mensagem não lida")
    default: return tr("\(count) unread bots", "\(count) bots com mensagens não lidas")
    }
  }
}

struct DevinMenu: View {
  @Environment(\.barColors) private var palette
  @ObservedObject var devin: Devin
  let pinned: Bool
  let dismiss: () -> Void

  var body: some View {
    VStack(spacing: 0) {
      if let bots = devin.snapshot?.bots, let first = bots.first {
        if pinned {
          HStack(spacing: 10) {
            Text("Devin").fontWeight(.semibold)
            Text(devin.summary).foregroundStyle(.secondary)
            Spacer()
            Text(tr("Open in browser", "Abrir no navegador")).foregroundStyle(.secondary)
          }.padding(.horizontal, 10).frame(height: 42)
          ScrollView {
            LazyVStack(spacing: 4) {
              ForEach(bots) { bot in
                Button {
                  devin.open(bot)
                  dismiss()
                } label: {
                  HStack(spacing: 12) {
                    Circle().fill(palette.accent).frame(width: 7, height: 7)
                    VStack(alignment: .leading, spacing: 4) {
                      Text(verbatim: bot.name).fontWeight(.semibold)
                      if !bot.preview.isEmpty {
                        Text(verbatim: bot.preview).foregroundStyle(.secondary)
                      }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "arrow.up.forward").foregroundStyle(palette.accent)
                  }.padding(.horizontal, 12).frame(height: 56)
                    .background(
                      palette.overlay.opacity(0.06), in: RoundedRectangle(cornerRadius: 9))
                }.accessibilityHint(tr("Open bot in browser", "Abrir bot no navegador"))
              }
            }.buttonStyle(Touch())
          }.frame(height: 120)
        } else {
          HStack(spacing: 10) {
            Text(verbatim: first.name).fontWeight(.semibold).foregroundStyle(palette.accent)
              .frame(maxWidth: 180, alignment: .leading).fixedSize(
                horizontal: false, vertical: true)
            Text(verbatim: first.preview).foregroundStyle(.secondary)
            Spacer(minLength: 0)
            if bots.count > 1 { Text("+\(bots.count - 1)").fixedSize() }
          }
        }
      } else {
        HStack(spacing: 10) {
          Image(systemName: devin.snapshot == nil ? "link.badge.plus" : "checkmark.circle")
            .foregroundStyle(palette.accent)
          Text("Devin").fontWeight(.semibold)
          Text(devin.summary).foregroundStyle(.secondary)
        }
      }
    }.font(.system(size: 13)).lineLimit(1).frame(maxWidth: 680)
  }
}
