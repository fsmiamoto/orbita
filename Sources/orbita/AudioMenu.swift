import SwiftUI

struct SoundMenu: View {
  @Environment(\.barColors) private var palette
  @ObservedObject var data: Samples
  let pinned: Bool
  @State private var routes: AudioRoutes?
  @State private var failed: AudioOutput?

  private var level: String {
    let value = data.volume.map { "\($0)%" } ?? tr("Unavailable", "Indisponível")
    return data.muted == true ? tr("Muted · ", "Sem som · ") + value : value
  }

  private var heading: String {
    if data.switchingOutput { return tr("Switching…", "Alterando…") }
    if let failed, !data.isCurrent(failed) {
      return tr("Switch not confirmed", "Troca não confirmada")
    }
    return tr("Outputs", "Saídas")
  }

  var body: some View {
    Group {
      if pinned {
        HStack(spacing: 18) {
          VStack(alignment: .leading, spacing: 8) {
            Label(tr("Output", "Saída"), systemImage: "speaker.wave.2.fill").foregroundStyle(
              palette.accent)
            Text(data.output ?? tr("Unavailable", "Indisponível"))
              .font(.system(size: 20, weight: .semibold, design: .rounded))
              .minimumScaleFactor(0.75).truncationMode(.middle)
            if let volume = data.volume {
              VolumeControl(data: data, volume: volume).id(data.device).id(data.outputUID)
            } else {
              Text("Volume · \(level)").foregroundStyle(.secondary)
            }
          }.frame(width: 218, alignment: .leading)
          Divider().frame(height: 126)
          VStack(alignment: .leading, spacing: 8) {
            Text(heading)
              .foregroundStyle(palette.accent)
            choices.frame(height: 92, alignment: .top)
            Label(routes?.input ?? tr("Unavailable", "Indisponível"), systemImage: "mic")
              .foregroundStyle(palette.foreground.opacity(0.75)).truncationMode(.middle)
              .accessibilityLabel(
                tr("Input: ", "Entrada: ") + (routes?.input ?? tr("Unavailable", "Indisponível")))
          }.frame(maxWidth: .infinity, alignment: .leading)
        }.task {
          while !Task.isCancelled {
            let next = await data.audioRoutes()
            guard !Task.isCancelled else { return }
            routes = next
            do { try await Task.sleep(for: .seconds(3)) } catch { return }
          }
        }
      } else {
        HStack(spacing: 16) {
          Label(tr("Sound", "Som"), systemImage: "speaker.wave.2.fill").foregroundStyle(
            palette.accent)
          Text(data.output ?? tr("Unavailable", "Indisponível")).truncationMode(.middle)
          Spacer(minLength: 0)
          Text(level).monospacedDigit().layoutPriority(1)
        }
      }
    }
    .font(.system(size: 13, weight: .medium)).lineLimit(1)
    .foregroundStyle(palette.foreground).tint(palette.accent)
    .padding(.horizontal, 20).frame(width: 530, height: pinned ? 174 : 44)
  }

  @ViewBuilder private var choices: some View {
    if let routes, !routes.outputs.isEmpty {
      ScrollView {
        VStack(spacing: 2) {
          ForEach(routes.outputs, id: \.uid) { output in
            let selected = data.isCurrent(output)
            Button {
              Task { failed = await data.selectOutput(output) ? nil : output }
            } label: {
              HStack(spacing: 8) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                  .foregroundStyle(selected ? palette.accent : palette.foreground.opacity(0.5))
                Text(output.name).truncationMode(.middle)
                Spacer(minLength: 0)
              }.padding(.horizontal, 8).frame(height: 29)
                .background(
                  palette.accent.opacity(selected ? 0.13 : 0), in: RoundedRectangle(cornerRadius: 8)
                )
            }.buttonStyle(Touch()).disabled(selected || data.switchingOutput)
              .accessibilityAddTraits(selected ? .isSelected : [])
          }
        }
      }.scrollBounceBehavior(.basedOnSize)
    } else {
      Text(routes == nil ? tr("Loading…", "Carregando…") : tr("Unavailable", "Indisponível"))
        .foregroundStyle(.secondary)
    }
  }
}

private struct VolumeControl: View {
  @ObservedObject var data: Samples
  let volume: Int
  @State private var dragging: Double?
  @State private var original: UInt32?
  @State private var originalUID: String?

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack {
        Text(data.muted == true ? tr("Muted", "Sem som") : "Volume")
        Spacer()
        Text("\(Int((dragging ?? Double(volume)).rounded()))%").monospacedDigit()
      }
      Slider(
        value: Binding(get: { dragging ?? Double(volume) }, set: { dragging = $0 }), in: 0...100
      ) {
        editing in
        if editing {
          original = data.device
          originalUID = data.outputUID
        } else {
          if let original, let dragging, let originalUID, !originalUID.isEmpty {
            data.setVolume(Int(dragging.rounded()), for: original, uid: originalUID)
          }
          original = nil
          dragging = nil
        }
      }.disabled(!data.adjustable || data.switchingOutput).accessibilityLabel(
        tr("Output volume", "Volume de saída"))
    }
  }
}
