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

extension DevinSnapshot {
  func previewIndex(for selectedID: String?) -> Int? {
    bots.firstIndex { $0.id == selectedID } ?? bots.indices.first
  }
}

struct DevinMenu: View {
  @Environment(\.barColors) private var palette
  @Environment(\.orbitaReduceMotion) private var reduce
  @ObservedObject var devin: Devin
  let pinned: Bool
  let dismiss: () -> Void
  @State private var selectedID: String?
  @State private var forward = true

  private var inboxTitle: String { tr("Devin inbox", "Caixa do Devin") }
  private var indexFont: Font { .system(size: 11.5, weight: .medium, design: .monospaced) }
  private var rowHeight: CGFloat { 38 }

  var body: some View {
    Group {
      if let snapshot = devin.snapshot, let index = snapshot.previewIndex(for: selectedID) {
        if pinned {
          GeometryReader { proxy in
            HStack(spacing: proxy.size.width < 670 ? 15 : 25) {
              inbox(snapshot.bots, selected: index)
                .frame(width: min(246, proxy.size.width * 0.35))
              Divider().frame(height: 146)
              reader(snapshot.bots[index], index: index, count: snapshot.bots.count)
            }.frame(height: proxy.size.height)
          }
        } else {
          peek(snapshot.bots[0], count: snapshot.bots.count)
        }
      } else {
        status
      }
    }.font(.system(size: 13, weight: .medium)).foregroundStyle(palette.foreground)
      .buttonStyle(Touch()).frame(maxWidth: 764).frame(height: pinned ? 174 : 44)
      .onChange(of: devin.snapshot?.bots.map(\.id), initial: true) { _, ids in
        // Stick to a bot through reorderings, but forget it when it leaves the inbox.
        if let selectedID, ids?.contains(selectedID) == true { return }
        selectedID = ids?.first
      }
  }

  private func position(_ index: Int, _ count: Int) -> String {
    String(format: "%02d / %02d", index + 1, count)
  }

  private func peek(_ bot: DevinSnapshot.Bot, count: Int) -> some View {
    HStack(spacing: 15) {
      Circle().fill(palette.accent).frame(width: 7, height: 7).accessibilityHidden(true)
      Text(position(0, count)).font(indexFont).fixedSize()
      Text(verbatim: bot.name).fontWeight(.semibold).foregroundStyle(palette.accent)
        .frame(maxWidth: 190, alignment: .leading).fixedSize(horizontal: false, vertical: true)
      Text(verbatim: bot.preview).frame(maxWidth: .infinity, alignment: .leading)
    }.lineLimit(1).foregroundStyle(palette.foreground.opacity(0.74))
  }

  private func inbox(_ bots: [DevinSnapshot.Bot], selected: Int) -> some View {
    let unread = tr(
      "\(bots.count) unread", bots.count == 1 ? "1 não lido" : "\(bots.count) não lidos")
    return VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 12) {
        Text(inboxTitle).font(.system(size: 14, weight: .semibold)).foregroundStyle(palette.accent)
          .accessibilityAddTraits(.isHeader)
        ViewThatFits(in: .horizontal) {
          Text(unread)
          Text(String(bots.count)).accessibilityLabel(unread)
        }.font(indexFont).foregroundStyle(palette.foreground.opacity(0.74))
      }.frame(height: 38)
      ScrollViewReader { proxy in
        ScrollView {
          LazyVStack(spacing: 0) {
            ForEach(Array(bots.enumerated()), id: \.element.id) { index, bot in
              let active = index == selected
              Button {
                guard !active else { return }
                forward = index > selected
                withAnimation(reduce ? nil : .spring(duration: 0.25, bounce: 0)) {
                  selectedID = bot.id
                  proxy.scrollTo(bot.id)
                }
              } label: {
                HStack(spacing: 14) {
                  Text(String(format: "%02d", index + 1)).font(indexFont)
                    .foregroundStyle(active ? palette.accent : palette.foreground.opacity(0.74))
                  Text(verbatim: bot.name).fontWeight(active ? .semibold : .medium)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }.padding(.horizontal, 10).frame(height: rowHeight)
              }.accessibilityLabel(Text(verbatim: bot.name))
                .accessibilityAddTraits(active ? .isSelected : [])
                .accessibilityHint(tr("Show preview", "Mostrar prévia"))
                .help(Text(verbatim: bot.name))
            }
          }.background(alignment: .top) {
            RoundedRectangle(cornerRadius: 7).fill(palette.accent.opacity(0.16))
              .frame(height: rowHeight).offset(y: CGFloat(selected) * rowHeight)
          }
        }.scrollBounceBehavior(.basedOnSize)
          .onChange(of: bots.map(\.id)) { proxy.scrollTo(bots[selected].id) }
      }.frame(height: rowHeight * 3)
    }.lineLimit(1)
  }

  private var pageTransition: AnyTransition {
    guard !reduce else { return .identity }
    let offset: CGFloat = forward ? 20 : -20
    return .asymmetric(insertion: .offset(y: offset), removal: .offset(y: -offset))
      .combined(with: .opacity)
  }

  private func reader(_ bot: DevinSnapshot.Bot, index: Int, count: Int) -> some View {
    VStack(alignment: .leading, spacing: 7) {
      Text(tr("PREVIEW", "PRÉVIA") + "  " + position(index, count))
        .font(indexFont).foregroundStyle(palette.accent)
        .contentTransition(reduce ? .identity : .numericText(value: Double(index)))
      ZStack {
        ScrollView {
          VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: bot.name).font(.system(size: 18, weight: .semibold))
              .accessibilityAddTraits(.isHeader)
            Text(
              verbatim: bot.preview.isEmpty
                ? tr("No preview available", "Prévia indisponível") : bot.preview
            )
            .font(.system(size: 15)).foregroundStyle(palette.foreground.opacity(0.74))
            .lineSpacing(2)
          }.frame(maxWidth: .infinity, alignment: .leading)
        }.scrollBounceBehavior(.basedOnSize).id(bot.id).transition(pageTransition)
      }.clipped()
      Button {
        devin.open(bot)
        dismiss()
      } label: {
        HStack(spacing: 5) {
          Text(tr("Open in Devin", "Abrir no Devin"))
          Image(systemName: "arrow.up.forward")
        }.font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.accent)
          .frame(height: 26)
      }.accessibilityLabel(Text(verbatim: tr("Open in Devin", "Abrir no Devin") + ", " + bot.name))
    }.frame(maxWidth: .infinity, alignment: .leading).frame(height: 146)
  }

  private var status: some View {
    let connected = devin.snapshot != nil
    let message = connected ? tr("No unread messages", "Nenhuma mensagem não lida") : devin.summary
    return HStack(spacing: 16) {
      if pinned && connected {
        Text("00").font(.system(size: 48, weight: .medium, design: .monospaced))
          .foregroundStyle(palette.accent).accessibilityHidden(true)
      } else {
        Image(systemName: connected ? "checkmark.circle" : "link.badge.plus")
          .foregroundStyle(palette.accent).accessibilityHidden(true)
      }
      if pinned {
        VStack(alignment: .leading, spacing: 3) {
          Text(inboxTitle).fontWeight(.semibold)
          Text(message).foregroundStyle(palette.foreground.opacity(0.74))
        }
      } else {
        Text("Devin").fontWeight(.semibold).foregroundStyle(palette.accent)
        Text(message).foregroundStyle(palette.foreground.opacity(0.74))
        Spacer(minLength: 0)
      }
    }
  }
}
