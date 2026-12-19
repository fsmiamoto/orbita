import CoreAudio
import SwiftUI

struct SoundMenu: View {
  @Environment(\.barColors) private var palette
  @Environment(\.orbitaReduceMotion) private var reduce
  @Namespace private var selection
  @ObservedObject var data: Samples
  let pinned: Bool
  @State private var routes: AudioRoutes?
  @State private var failed: AudioOutput?

  private var feedback: Animation? { reduce ? nil : .easeOut(duration: 0.16) }
  private var output: String { data.output ?? tr("Unavailable", "Indisponível") }
  private var input: String { routes?.input ?? tr("Unavailable", "Indisponível") }

  private var heading: String {
    if data.switchingOutput { return tr("Switching…", "Alterando…") }
    if let failed, !data.isCurrent(failed) {
      return tr("Switch not confirmed", "Troca não confirmada")
    }
    return tr("Switch output", "Alterar saída")
  }

  private var connection: String? {
    switch data.transport {
    case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: "Bluetooth"
    case kAudioDeviceTransportTypeBuiltIn: tr("Built-in", "Integrada")
    case kAudioDeviceTransportTypeUSB: "USB"
    case kAudioDeviceTransportTypeAirPlay: "AirPlay"
    case kAudioDeviceTransportTypeHDMI: "HDMI"
    case kAudioDeviceTransportTypeDisplayPort: "DisplayPort"
    case kAudioDeviceTransportTypeThunderbolt: "Thunderbolt"
    case kAudioDeviceTransportTypeVirtual: "Virtual"
    default: nil
    }
  }

  private func symbol(_ name: String) -> String {
    let name = name.lowercased()
    if name.contains("macbook") { return "laptopcomputer" }
    if name.contains("display") { return "display" }
    if ["airpods", "headphone", "headset", "earbud", "fone"].contains(where: name.contains) {
      return "headphones"
    }
    return "hifispeaker.2"
  }

  var body: some View {
    Group {
      if pinned {
        GeometryReader { space in
          let gap = min(34, max(12, (space.size.width - 420) / 10))
          HStack(spacing: gap) {
            controls.frame(maxWidth: .infinity, alignment: .leading)
            Divider().frame(height: 120)
            switcher.frame(maxWidth: .infinity, alignment: .leading)
          }.frame(maxHeight: .infinity)
        }.task {
          while !Task.isCancelled {
            let next = await data.audioRoutes()
            guard !Task.isCancelled else { return }
            routes = next
            do { try await Task.sleep(for: .seconds(3)) } catch { return }
          }
        }
      } else {
        peek
      }
    }
    .font(.system(size: 14, weight: .medium)).lineLimit(1)
    .foregroundStyle(palette.foreground).tint(palette.accent)
    .frame(maxWidth: 764).frame(height: pinned ? 174 : 44)
  }

  private var peek: some View {
    HStack(spacing: 14) {
      Image(systemName: symbol(output)).font(.system(size: 18)).accessibilityHidden(true)
      Text(output).truncationMode(.middle)
      if let connection {
        Text(connection).font(.system(size: 12)).foregroundStyle(palette.foreground.opacity(0.75))
      }
      Spacer(minLength: 0)
      Image(systemName: data.muted == true ? "speaker.slash" : "speaker.wave.2")
        .contentTransition(reduce ? .identity : .symbolEffect(.replace))
        .animation(feedback, value: data.muted)
        .accessibilityHidden(true)
      if let volume = data.volume {
        let level = data.muted == true ? 0 : CGFloat(volume) / 100
        Capsule().fill(palette.overlay.opacity(0.15))
          .frame(width: 130, height: 4)
          .overlay(alignment: .leading) {
            Capsule().fill(palette.accent).frame(width: 130 * level)
          }
          .animation(feedback, value: level)
          .accessibilityHidden(true)
      }
      Text(data.muted == true ? tr("Muted", "Sem som")
        : data.volume.map { "\($0)%" } ?? tr("Unavailable", "Indisponível"))
        .font(.system(size: 12, weight: .semibold)).monospacedDigit()
        .foregroundStyle(palette.accent).fixedSize()
        .contentTransition(.numericText(value: Double(data.volume ?? 0)))
        .animation(feedback, value: data.volume)
    }
  }

  private var controls: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text(data.muted == true ? tr("Output · Muted", "Saída · Sem som") : tr("Output", "Saída"))
        .font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.accent)
        .contentTransition(.opacity).animation(feedback, value: data.muted)
      HStack(spacing: 10) {
        Image(systemName: symbol(output)).font(.system(size: 21)).accessibilityHidden(true)
          .contentTransition(reduce ? .identity : .symbolEffect(.replace))
        Text(output).font(.system(size: 20, weight: .semibold))
          .minimumScaleFactor(0.75).truncationMode(.middle).help(output).contentTransition(.opacity)
      }.animation(feedback, value: output)
      VolumeControl(data: data, feedback: feedback).id(data.device).id(data.outputUID)
    }
  }

  private var switcher: some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack(spacing: 8) {
        Text(heading).fontWeight(.semibold).foregroundStyle(palette.accent).layoutPriority(1)
        Spacer(minLength: 0)
        Label(input, systemImage: "mic")
          .foregroundStyle(palette.foreground.opacity(0.75)).truncationMode(.middle)
          .accessibilityLabel(tr("Input: ", "Entrada: ") + input).help(input)
      }.font(.system(size: 12))
      choices.frame(height: 110, alignment: .top)
    }
  }

  @ViewBuilder private var choices: some View {
    if let routes, !routes.outputs.isEmpty {
      ScrollView {
        VStack(spacing: 4) {
          ForEach(routes.outputs, id: \.uid) { output in
            let selected = data.isCurrent(output)
            Button {
              Task { failed = await data.selectOutput(output) ? nil : output }
            } label: {
              HStack(spacing: 10) {
                Image(systemName: symbol(output.name)).font(.system(size: 17))
                  .frame(width: 20).accessibilityHidden(true)
                Text(output.name).truncationMode(.middle)
                Spacer(minLength: 0)
                if selected {
                  Image(systemName: "checkmark").accessibilityHidden(true)
                    .transition(.scale(scale: 0.7).combined(with: .opacity))
                }
              }.padding(.horizontal, 10).frame(height: 34)
                .foregroundStyle(selected ? palette.accent : palette.foreground)
                .background {
                  if selected {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                      .fill(palette.accent.opacity(0.13))
                      .matchedGeometryEffect(id: "output", in: selection)
                      .transition(.identity)
                  }
                }
            }.buttonStyle(Touch()).disabled(selected || data.changingAudio)
              .accessibilityAddTraits(selected ? .isSelected : []).help(output.name)
          }
        }.animation(reduce ? nil : .smooth(duration: 0.22), value: data.outputUID)
      }.scrollBounceBehavior(.basedOnSize)
    } else {
      Text(routes == nil ? tr("Loading…", "Carregando…") : tr("Unavailable", "Indisponível"))
        .foregroundStyle(.secondary)
    }
  }
}

private struct VolumeControl: View {
  @Environment(\.barColors) private var palette
  @ObservedObject var data: Samples
  let feedback: Animation?
  @State private var dragging: Double?
  @State private var original: UInt32?
  @State private var originalUID: String?
  @State private var muteFailed = false

  var body: some View {
    HStack(spacing: 10) {
      let muted = data.muted == true
      let action = muted ? tr("Unmute", "Ativar som") : tr("Mute", "Silenciar")
      Button {
        guard let id = data.device, let uid = data.outputUID else { return }
        Task { muteFailed = !(await data.setMuted(!muted, for: id, uid: uid)) }
      } label: {
        Image(systemName: muted ? "speaker.slash" : "speaker.wave.2")
          .font(.system(size: 19)).frame(width: 32, height: 32)
          .foregroundStyle(data.canMute ? palette.accent : palette.foreground.opacity(0.55))
          .contentTransition(feedback == nil ? .identity : .symbolEffect(.replace))
          .animation(feedback, value: muted)
      }.buttonStyle(Touch()).disabled(!data.canMute || data.changingAudio)
        .accessibilityLabel(action).help(action)
      if let volume = data.volume {
        Slider(
          value: Binding(get: { dragging ?? Double(volume) }, set: { dragging = $0 }), in: 0...100
        ) { editing in
          if editing {
            original = data.device
            originalUID = data.outputUID
          } else {
            if let original, let dragging, let originalUID, !originalUID.isEmpty {
              data.setVolume(Int(dragging.rounded()), for: original, uid: originalUID)
            }
            original = nil
            originalUID = nil
            dragging = nil
          }
        }
          // A non-key panel grays out the track. Tint just the fill up to the native thumb.
          .overlay {
            if data.adjustable && !data.changingAudio {
              GeometryReader { frame in
                let progress = (dragging ?? Double(volume)) / 100
                Capsule().fill(palette.accent.opacity(muted ? 0.4 : 1))
                  .frame(width: max(0, frame.size.width - 20) * progress, height: 6)
                  .frame(maxHeight: .infinity)
                  .animation(dragging == nil ? feedback : nil, value: volume)
              }.allowsHitTesting(false).accessibilityHidden(true)
            }
          }
          .disabled(!data.adjustable || data.changingAudio)
          .accessibilityLabel(tr("Output volume", "Volume de saída"))
        Text("\(Int((dragging ?? Double(volume)).rounded()))%").monospacedDigit()
          .frame(width: 43, alignment: .trailing)
          .contentTransition(.numericText(value: Double(volume)))
          .animation(dragging == nil ? feedback : nil, value: volume)
      } else {
        Text(tr("Volume unavailable", "Volume indisponível")).foregroundStyle(.secondary)
      }
    }.overlay(alignment: .bottomLeading) {
      if muteFailed {
        Text(tr("Mute change not confirmed", "Alteração de som não confirmada"))
          .font(.system(size: 12)).foregroundStyle(palette.warning).offset(y: 16)
      }
    }.onChange(of: data.muted) { muteFailed = false }
  }
}
