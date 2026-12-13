import SwiftUI

struct SpaceWindow: Decodable, Identifiable, Equatable, Sendable {
  let id: UInt32
  let pid: Int32
  let app: String?
  let workspace: String
  let title: String?

  enum CodingKeys: String, CodingKey {
    case id = "window-id"
    case pid = "app-pid"
    case app = "app-name"
    case workspace
    case title = "window-title"
  }

  var label: String { app?.nonBlank ?? tr("App unavailable", "App indisponível") }
  var caption: String { title?.nonBlank ?? tr("Window #\(id)", "Janela nº \(id)") }
}

extension String {
  fileprivate var nonBlank: String? {
    let text = trimmingCharacters(in: .whitespacesAndNewlines)
    return text.isEmpty ? nil : text
  }
}

// Keep bounded, blocking CLI reads off MainActor. A cancelled request waiting for
// the actor must not launch another read or turn a late reply into a focus.
actor WindowClient {
  let run: @Sendable ([String]) -> String?
  init(run: @escaping @Sendable ([String]) -> String?) { self.run = run }

  func list(_ name: String, titles: Bool = true) -> [SpaceWindow]? {
    guard !Task.isCancelled, !name.isEmpty, !name.hasPrefix("-"),
      let json = run([
        "list-windows", "--workspace", name, "--json", "--format",
        "%{window-id} %{app-pid} %{app-name} %{workspace}" + (titles ? " %{window-title}" : ""),
      ]), !Task.isCancelled,
      let rows = try? JSONDecoder().decode([SpaceWindow].self, from: Data(json.utf8)),
      rows.allSatisfy({ $0.workspace == name && $0.id > 0 && $0.pid > 0 }),
      Set(rows.map(\.id)).count == rows.count
    else { return nil }
    return rows
  }

  func focus(_ target: SpaceWindow, in name: String) -> Bool {
    // Titles change as tabs switch. Revalidate ownership and membership instead.
    guard target.workspace == name,
      let current = list(name)?.first(where: { $0.id == target.id }),
      current.pid == target.pid, current.app == target.app, !Task.isCancelled
    else { return false }
    return run(["focus", "--window-id", String(target.id)]) != nil
  }
}

struct SpaceContext: View {
  let name: String
  let pinned: Bool
  let dismiss: () -> Void

  private static let client: WindowClient = {
    let binary = Spaces.binary
    return WindowClient { command(binary, $0, timeout: 1) }
  }()

  var body: some View {
    WindowList(name: name, pinned: pinned, dismiss: dismiss, client: Self.client)
      .id(name).id(pinned)
  }
}

private struct WindowList: View {
  @Environment(\.barColors) private var palette
  let name: String
  let pinned: Bool
  let dismiss: () -> Void
  let client: WindowClient
  @State private var rows: [SpaceWindow]?
  @State private var loading = true
  @State private var target: SpaceWindow?
  @State private var request = 0
  @State private var failed = false

  private var summary: String {
    if loading { return tr("Loading…", "Carregando…") }
    guard let rows else { return tr("Windows unavailable", "Janelas indisponíveis") }
    if rows.isEmpty { return tr("No windows", "Nenhuma janela") }
    return rows.count == 1
      ? tr("1 window", "1 janela") : tr("\(rows.count) windows", "\(rows.count) janelas")
  }

  private var apps: String {
    var seen = Set<String>()
    return (rows ?? []).map(\.label).filter { seen.insert($0).inserted }.joined(separator: " · ")
  }

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 10) {
        Image(systemName: "macwindow.on.rectangle").foregroundStyle(palette.accent)
        Text(name).fontWeight(.semibold).layoutPriority(1)
        Text(summary).foregroundStyle(.secondary).fixedSize()
        Spacer(minLength: 0)
        Text(failed ? tr("Couldn’t focus window", "Não foi possível focar a janela") : apps)
          .foregroundStyle(palette.accent)
      }.padding(.horizontal, 9).frame(height: 44)
      if pinned {
        ScrollView {
          LazyVStack(spacing: 4) {
            ForEach(rows ?? []) { row in
              Button {
                guard !loading else { return }
                loading = true
                target = row
                request += 1
              } label: {
                HStack(spacing: 12) {
                  Text(row.label).fontWeight(.medium).frame(width: 132, alignment: .leading)
                  Text(row.caption).foregroundStyle(.secondary).truncationMode(.middle)
                  Spacer(minLength: 0)
                  Image(systemName: "arrow.up.forward").foregroundStyle(palette.accent)
                }.padding(.horizontal, 10).frame(height: 36)
                  .background(palette.overlay.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
              }.accessibilityHint(tr("Focus window \(row.id)", "Focar a janela \(row.id)"))
            }
          }.buttonStyle(Touch()).disabled(loading)
        }.frame(height: 120)
      }
    }.font(.system(size: 13)).lineLimit(1).padding(.horizontal, 10)
      .frame(maxWidth: 530).frame(height: pinned ? 174 : 44, alignment: .top)
      .onDisappear { target = nil }
      .task(id: request) {
        guard !Task.isCancelled else { return }
        if let target {
          self.target = nil  // Consume once, even if SwiftUI restarts this task.
          let focused = await client.focus(target, in: name)
          guard !Task.isCancelled else { return }
          if focused {
            dismiss()
            return
          }
          failed = true
          rows = nil
        }
        let result = await client.list(name, titles: pinned)
        guard !Task.isCancelled else { return }
        rows = result
        loading = false
      }
  }
}
