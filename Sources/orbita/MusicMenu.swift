import SwiftUI

struct MusicMenu: View {
  @Environment(\.barColors) private var palette
  @ObservedObject var music: Music
  let pinned: Bool

  var body: some View {
    Group {
      switch music.display.state {
      case .idle: message(tr("Nothing playing", "Nada tocando"))
      case .unavailable: message(tr("Playback unavailable", "Reprodução indisponível"))
      case .track(let track):
        if pinned {
          player(track)
        } else {
          HStack(spacing: 12) {
            Image(systemName: symbol(track)).foregroundStyle(palette.accent)
              .accessibilityLabel(status(track))
            Text(track.title).fontWeight(.semibold)
            Spacer(minLength: 0)
            if let artist = track.artist {
              Text(artist).foregroundStyle(palette.foreground.opacity(0.75))
                .frame(maxWidth: 190, alignment: .trailing)
            }
          }
        }
      }
    }.font(.system(size: 14, weight: .medium)).lineLimit(1)
      .foregroundStyle(palette.foreground)
      .padding(.horizontal, 20).frame(width: 530, height: pinned ? 174 : 44)
  }

  private func symbol(_ track: MusicTrack) -> String {
    switch track.isPlaying {
    case true?: "waveform"
    case false?: "pause.fill"
    case nil: "music.note"
    }
  }

  private func status(_ track: MusicTrack) -> String {
    switch track.isPlaying {
    case true?: tr("Now playing", "Tocando agora")
    case false?: tr("Paused", "Em pausa")
    case nil: tr("Music", "Música")
    }
  }

  private func message(_ text: String) -> some View {
    HStack(spacing: 10) {
      Image(systemName: "music.note").foregroundStyle(palette.accent)
      Text(text).foregroundStyle(.secondary)
    }
  }

  private var cover: some View {
    let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
    return Group {
      if let image = music.display.artwork {
        Image(decorative: image, scale: 1).resizable().scaledToFill()
      } else {
        Image(systemName: "music.note").font(.system(size: 44)).foregroundStyle(palette.accent)
      }
    }.frame(width: 128, height: 128)
      .background(palette.accent.opacity(0.14)).clipShape(shape)
      .overlay(shape.strokeBorder(palette.overlay.opacity(0.1)))
      .accessibilityHidden(true)
  }

  private func player(_ track: MusicTrack) -> some View {
    HStack(spacing: 20) {
      cover
      VStack(alignment: .leading, spacing: 5) {
        if music.changingTrack {
          Label(tr("Changing tracks…", "Trocando faixa…"), systemImage: "ellipsis")
            .foregroundStyle(palette.accent)
        } else if music.commandFailed {
          Text(tr("Command failed", "Falha no comando")).foregroundStyle(palette.warning)
        } else {
          Label(status(track), systemImage: symbol(track)).foregroundStyle(palette.accent)
        }
        Text(track.title).font(.system(size: 21, weight: .semibold, design: .rounded))
          .minimumScaleFactor(0.8).layoutPriority(1)
        Text([track.artist, track.album].compactMap { $0 }.joined(separator: " · "))
          .foregroundStyle(palette.foreground.opacity(0.75))
        if let timeline = music.display.timeline {
          if timeline.rate == 0 {
            progress(timeline.fraction(at: .now))
          } else {
            TimelineView(.periodic(from: .now, by: 1)) { tick in
              progress(timeline.fraction(at: tick.date))
            }
          }
        } else {
          Spacer(minLength: 0)
        }
        HStack(spacing: 10) {
          control(.previous, "backward.fill", tr("Previous track", "Faixa anterior"))
          switch track.isPlaying {
          case true?: control(.togglePlayPause, "pause.fill", tr("Pause", "Pausar"), primary: true)
          case false?:
            control(.togglePlayPause, "play.fill", tr("Play", "Reproduzir"), primary: true)
          case nil:
            control(
              .togglePlayPause, "playpause.fill", tr("Play or pause", "Reproduzir ou pausar"),
              primary: true)
          }
          control(.next, "forward.fill", tr("Next track", "Próxima faixa"))
        }.buttonStyle(Touch()).disabled(music.sending || music.changingTrack)
      }.frame(maxWidth: .infinity, alignment: .leading)
    }.frame(height: 128)
  }

  private func progress(_ fraction: Double) -> some View {
    GeometryReader { frame in
      Capsule().fill(palette.foreground.opacity(0.18))
        .overlay(alignment: .leading) {
          Capsule().fill(palette.accent).frame(width: frame.size.width * fraction)
        }
    }.frame(height: 3).frame(maxHeight: .infinity)
      .accessibilityElement()
      .accessibilityLabel(tr("Playback progress", "Progresso da reprodução"))
      .accessibilityValue(Text(fraction, format: .percent.precision(.fractionLength(0))))
  }

  private func control(
    _ action: MusicAction, _ icon: String, _ label: String, primary: Bool = false
  )
    -> some View
  {
    Button {
      Task { await music.send(action) }
    } label: {
      Image(systemName: icon).font(.system(size: 18, weight: .medium))
        .foregroundStyle(primary ? palette.onAccent : palette.foreground)
        .frame(width: 40, height: 40)
        .background(primary ? palette.accent : .clear, in: Circle())
    }.accessibilityLabel(label)
  }
}
