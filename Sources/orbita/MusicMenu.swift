import SwiftUI

struct MusicMenu: View {
  @Environment(\.barColors) private var palette
  @ObservedObject var music: Music
  let pinned: Bool

  var body: some View {
    Group {
      if pinned, let youtube = music.youtube {
        youtubePlayer(youtube).frame(maxWidth: 752)
      } else {
        standard.padding(.horizontal, 20).frame(width: 530)
      }
    }.font(.system(size: 14, weight: .medium)).lineLimit(1)
      .foregroundStyle(palette.foreground)
      .frame(height: pinned ? 174 : 44)
  }

  @ViewBuilder private var standard: some View {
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
      if pinned && music.youtubeAvailable { pinButton(compact: false) }
    }
  }

  private func cover(_ image: CGImage?, width: CGFloat, height: CGFloat) -> some View {
    let shape = RoundedRectangle(cornerRadius: min(12, height / 6), style: .continuous)
    return Group {
      if let image {
        Image(decorative: image, scale: 1).resizable().scaledToFill()
      } else {
        Image(systemName: "music.note").font(.system(size: height * 0.35)).foregroundStyle(
          palette.accent)
      }
    }.frame(width: width, height: height)
      .background(palette.accent.opacity(0.14)).clipShape(shape)
      .overlay(shape.strokeBorder(palette.overlay.opacity(0.1)))
      .accessibilityHidden(true)
  }

  private func player(_ track: MusicTrack) -> some View {
    HStack(spacing: 20) {
      cover(music.display.artwork, width: 128, height: 128)
      VStack(alignment: .leading, spacing: 5) {
        HStack {
          if music.changingTrack {
            Label(tr("Changing tracks…", "Trocando faixa…"), systemImage: "ellipsis")
              .foregroundStyle(palette.accent)
          } else if music.commandFailed {
            Text(tr("Command failed", "Falha no comando")).foregroundStyle(palette.warning)
          } else {
            Label(status(track), systemImage: symbol(track)).foregroundStyle(palette.accent)
          }
          if music.youtubeAvailable {
            Spacer(minLength: 0)
            pinButton(compact: false)
          }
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
          transport(track.isPlaying)
        }
      }.frame(maxWidth: .infinity, alignment: .leading)
    }.frame(height: 128)
  }

  private func transport(_ playing: Bool?) -> some View {
    Group {
      control(.previous, "backward.fill", tr("Previous track", "Faixa anterior"))
      switch playing {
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

extension MusicMenu {
  fileprivate func youtubePlayer(_ youtube: YouTubeSnapshot) -> some View {
    GeometryReader { frame in
      let width = frame.size.width
      let gap: CGFloat = width < 640 ? 12 : 18
      let queueWidth = width * 0.37
      // Keep the transport and pin visible as the workspace rail shrinks.
      let controlsWidth: CGFloat = 210
      let artWidth = min(176, width - queueWidth - 3 * gap - controlsWidth - 1)
      HStack(spacing: gap) {
        if artWidth >= 88 {
          cover(youtube.current.artwork, width: artWidth, height: artWidth * 9 / 16)
        }
        VStack(alignment: .leading, spacing: 4) {
          HStack(spacing: 5) {
            Image(systemName: "play.circle").foregroundStyle(.white)
              .background(.red, in: Circle()).font(.system(size: 15, weight: .medium))
              .accessibilityHidden(true)
            Text("YouTube Music").font(.system(size: 12, weight: .semibold))
              .foregroundStyle(palette.accent)
            Spacer(minLength: 0)
            pinButton(compact: true)
          }
          Text(youtube.current.title).font(.system(size: 21, weight: .semibold, design: .rounded))
            .minimumScaleFactor(0.8).help(youtube.current.title)
          if let artist = youtube.current.artist {
            Text(artist).foregroundStyle(palette.foreground.opacity(0.75))
          }
          if let timeline = youtube.timeline {
            SeekBar(timeline: timeline) { music.sendYouTube("seek", value: $0) }
              .id(youtube.token)
          } else {
            Spacer(minLength: 0)
          }
          HStack(spacing: 4) {
            transport(youtube.playing)
            Spacer(minLength: 0)
            likeButton(youtube.liked)
          }.padding(.horizontal, -6)
        }.frame(maxWidth: .infinity, alignment: .leading)
        Divider()
        queue(youtube.queue).frame(width: queueWidth, alignment: .leading)
      }
    }.frame(height: 142)
  }

  fileprivate func pinButton(compact: Bool) -> some View {
    let locked = music.youtubePinned
    let label =
      locked
      ? tr("Follow active player", "Seguir o player ativo")
      : tr("Pin YouTube Music", "Fixar YouTube Music")
    return Button {
      music.toggleYouTubePin()
    } label: {
      HStack(spacing: 4) {
        Image(systemName: locked ? "pin.fill" : "pin")
        Text(compact ? (locked ? tr("Pinned", "Fixado") : tr("Pin", "Fixar")) : label)
      }.font(.system(size: 11, weight: .semibold))
        .foregroundStyle(locked ? palette.accent : palette.foreground.opacity(0.8))
        .padding(.horizontal, 5).frame(height: 23)
    }.buttonStyle(Touch()).help(label).accessibilityLabel(label)
      .accessibilityAddTraits(locked ? .isSelected : [])
  }

  fileprivate func likeButton(_ liked: Bool?) -> some View {
    let label =
      liked == nil
      ? tr("Sign in to YouTube Music to like tracks", "Entre no YouTube Music para curtir faixas")
      : (liked == true ? tr("Remove like", "Remover curtida") : tr("Like", "Curtir"))
    return Button {
      music.sendYouTube("like")
    } label: {
      Image(systemName: liked == true ? "hand.thumbsup.fill" : "hand.thumbsup")
        .foregroundStyle(liked == true ? palette.accent : palette.foreground)
        .font(.system(size: 17)).frame(width: 40, height: 40)
    }.buttonStyle(Touch()).disabled(liked == nil).opacity(liked == nil ? 0.4 : 1)
      .help(label).accessibilityLabel(label).accessibilityAddTraits(
        liked == true ? .isSelected : [])
  }

  fileprivate func queue(_ tracks: [YouTubeTrack]) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(tr("Up next", "A seguir")).font(.system(size: 12, weight: .semibold))
        .foregroundStyle(palette.accent).frame(height: 20)
      if tracks.isEmpty {
        Text(tr("Queue is empty", "Fila vazia")).foregroundStyle(.secondary)
      }
      ForEach(tracks.prefix(3).indices, id: \.self) { index in
        let track = tracks[index]
        Button {
          music.sendYouTube("select", value: Double(index))
        } label: {
          HStack(spacing: 10) {
            cover(track.artwork, width: 55, height: 31)
            VStack(alignment: .leading, spacing: 1) {
              Text(track.title).font(.system(size: 13, weight: .semibold))
              if let artist = track.artist {
                Text(artist).font(.system(size: 11)).foregroundStyle(
                  palette.foreground.opacity(0.75))
              }
            }
            Spacer(minLength: 0)
          }.frame(height: 38).padding(.horizontal, 4)
        }.padding(.horizontal, -4).buttonStyle(Touch())
          .help(tr("Play ", "Reproduzir ") + track.title)
      }
      Spacer(minLength: 0)
    }
  }
}

private struct SeekBar: View {
  @Environment(\.barColors) private var palette
  @GestureState private var dragging: Double?
  let timeline: PlaybackTimeline
  let seek: (Double) -> Void

  var body: some View {
    TimelineView(.animation(minimumInterval: 1, paused: timeline.rate == 0)) { tick in
      let fraction = dragging ?? timeline.fraction(at: tick.date)
      let elapsed = fraction * timeline.duration
      HStack(spacing: 8) {
        Text(clock(elapsed))
        GeometryReader { frame in
          let width = max(1, frame.size.width)
          Capsule().fill(palette.foreground.opacity(0.18))
            .overlay(alignment: .leading) {
              Capsule().fill(palette.accent).frame(width: fraction * width)
            }
            .frame(height: 3).frame(height: frame.size.height)
            .contentShape(Rectangle())
            .gesture(
              DragGesture(minimumDistance: 0)
                .updating($dragging) { value, state, _ in
                  state = min(1, max(0, value.location.x / width))
                }
                .onEnded { value in
                  seek(min(1, max(0, value.location.x / width)) * timeline.duration)
                })
        }
        Text(clock(timeline.duration))
      }.font(.system(size: 10, weight: .medium)).monospacedDigit()
        .foregroundStyle(palette.foreground.opacity(0.8))
        .accessibilityElement()
        .accessibilityLabel(tr("Playback position", "Posição da reprodução"))
        .accessibilityValue(clock(elapsed) + " / " + clock(timeline.duration))
        .accessibilityAdjustableAction { direction in
          seek(max(0, min(timeline.duration, elapsed + (direction == .increment ? 5 : -5))))
        }
    }.frame(height: 18)
  }

  private func clock(_ seconds: Double) -> String {
    Duration.seconds(seconds.rounded(.down)).formatted(.time(pattern: .minuteSecond))
  }
}
