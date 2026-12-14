import SwiftUI

// Observe playback here, not on the whole rail.
struct MusicSlot: View {
  @ObservedObject var music: Music

  let drawer: Drawer

  var body: some View {
    let snapshot = music.display
    Button {
      drawer.click(.widget(.music))
    } label: {
      icon(snapshot).frame(width: Widget.music.width, height: 30)
    }.accessibilityLabel(Widget.music.title)
      .accessibilityValue(value(snapshot.state))
  }

  private func value(_ state: MusicState) -> String {
    switch state {
    case .track(let track): track.title + ", " + track.status
    case .idle: tr("Nothing playing", "Nada tocando")
    case .unavailable: tr("Playback unavailable", "Reprodução indisponível")
    }
  }

  @ViewBuilder private func icon(_ snapshot: MusicSnapshot) -> some View {
    if case .track(let track) = snapshot.state, let image = snapshot.artwork?.image {
      Image(decorative: image, scale: 1).resizable().scaledToFill()
        .frame(width: 22, height: 22).clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(alignment: .bottomTrailing) {
          if let playing = track.isPlaying {
            Image(systemName: playing ? "play.fill" : "pause.fill")
              .font(.system(size: 7, weight: .bold)).foregroundStyle(.white)
              .frame(width: 12, height: 12).background(.black, in: Circle())
              .offset(x: 3, y: 2)
          }
        }
    } else {
      Image(systemName: "music.note")
    }
  }
}

private extension MusicTrack {
  var status: String {
    switch isPlaying {
    case true?: tr("Now playing", "Tocando agora")
    case false?: tr("Paused", "Em pausa")
    case nil: tr("Music", "Música")
    }
  }
}

struct MusicMenu: View {
  @Environment(\.barColors) private var palette
  @ObservedObject var music: Music
  let pinned: Bool

  var body: some View {
    Group {
      if pinned, let youtube = music.youtube {
        youtubePlayer(youtube).frame(maxWidth: 752)
      } else {
        standard.padding(.horizontal, 10).frame(maxWidth: 560)
      }
    }.font(.system(size: 14, weight: .medium)).lineLimit(1)
      .foregroundStyle(palette.foreground).buttonStyle(Touch())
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
            .accessibilityLabel(track.status)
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

  private func message(_ text: String) -> some View {
    HStack(spacing: 10) {
      Image(systemName: "music.note").foregroundStyle(palette.accent)
      Text(text).foregroundStyle(.secondary)
      if pinned && music.youtubeAvailable { pinButton(compact: false) }
    }
  }

  private func sleeve(_ art: CoverArt?, width: CGFloat) -> some View {
    let side = width / 1.5
    let tint = art?.tint.map { Color(cgColor: $0) } ?? palette.accent
    return cover(art?.image, width: side, height: side)
      .frame(width: width, alignment: .leading)
      .background {
        RadialGradient(colors: [tint.opacity(0.36), .clear], center: .center,
          startRadius: 0, endRadius: side * 1.1)
          .frame(width: side * 2.2, height: 174)
        Canvas { context, size in
          let r = side * 0.47
          let center = CGPoint(x: size.width / 2, y: size.height / 2)
          func ring(_ radius: CGFloat) -> Path {
            Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius,
              width: 2 * radius, height: 2 * radius))
          }
          let disc = ring(r)
          context.fill(disc, with: .color(Color(white: 0.045)))
          context.stroke(disc, with: .color(.white.opacity(0.32)), lineWidth: 1)
          var sheen = Path()
          for angle in [-52.0, 42.0] {
            sheen.move(to: center)
            sheen.addArc(center: center, radius: r, startAngle: .degrees(angle - 14),
              endAngle: .degrees(angle + 14), clockwise: false)
          }
          context.fill(sheen, with: .color(.white.opacity(0.12)))
          var grooves = Path()
          for i in 1...8 { grooves.addPath(ring(r * (1 - CGFloat(i) * 0.07))) }
          context.stroke(grooves, with: .color(.white.opacity(0.13)), lineWidth: 0.5)
          context.fill(ring(r * 0.37), with: .color(tint))
          context.fill(ring(2), with: .color(.black))
        }.frame(width: side, height: side).offset(x: side * 0.27)
      }
      .allowsHitTesting(false).accessibilityHidden(true)
  }

  private func cover(_ image: CGImage?, width: CGFloat, height: CGFloat) -> some View {
    let shape = RoundedRectangle(cornerRadius: min(6, height / 6), style: .continuous)
    return Group {
      if let image {
        Image(decorative: image, scale: 1).resizable().scaledToFill()
      } else {
        ZStack {
          palette.background
          palette.accent.opacity(0.14)
          Image(systemName: "music.note").font(.system(size: height * 0.35))
            .foregroundStyle(palette.accent)
        }
      }
    }.frame(width: width, height: height).clipShape(shape)
      .accessibilityHidden(true)
  }

  private func player(_ track: MusicTrack) -> some View {
    HStack(spacing: 20) {
      sleeve(music.display.artwork, width: 192)
      VStack(alignment: .leading, spacing: 5) {
        HStack {
          Text(music.changingTrack ? tr("Changing tracks…", "Trocando faixa…")
            : music.commandFailed ? tr("Command failed", "Falha no comando") : track.status)
            .foregroundStyle(music.commandFailed && !music.changingTrack ? palette.warning : palette.accent)
          if music.youtubeAvailable {
            Spacer(minLength: 0)
            pinButton(compact: true)
          }
        }
        Text(track.title).font(.system(size: 18, weight: .semibold, design: .rounded))
          .help(track.title)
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
    }.frame(height: 142)
  }

  private func transport(_ playing: Bool?) -> some View {
    let toggle: (icon: String, label: String) = switch playing {
    case true?: ("pause.fill", tr("Pause", "Pausar"))
    case false?: ("play.fill", tr("Play", "Reproduzir"))
    case nil: ("playpause.fill", tr("Play or pause", "Reproduzir ou pausar"))
    }
    return Group {
      control(.previous, "backward.fill", tr("Previous track", "Faixa anterior"))
      control(.togglePlayPause, toggle.icon, toggle.label, primary: true)
      control(.next, "forward.fill", tr("Next track", "Próxima faixa"))
    }.disabled(music.sending || music.changingTrack)
  }

  private func progress(_ fraction: Double) -> some View {
    Capsule().fill(palette.foreground.opacity(0.18))
      .overlay { Capsule().fill(palette.accent).scaleEffect(x: fraction, anchor: .leading) }
      .frame(height: 3).frame(maxHeight: .infinity)
      .accessibilityElement()
      .accessibilityLabel(tr("Playback progress", "Progresso da reprodução"))
      .accessibilityValue("\(Int((fraction * 100).rounded()))%")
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
      let gap: CGFloat = width < 640 ? 10 : 18
      // A queue can arrive or disappear mid-track. Only the metadata may expand:
      // keep every action (including the seek range) at the same coordinates.
      let queueWidth = width * 0.32
      let playerWidth = width - queueWidth - 2 * gap - 1
      let artWidth = min(192, playerWidth - gap - 212)
      let controls = playerWidth - (artWidth >= 78 ? artWidth + gap : 0)
      HStack(spacing: gap) {
        if artWidth >= 78 {
          sleeve(youtube.current.artwork, width: artWidth)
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
          }.frame(width: controls)
          Text(youtube.current.title).font(.system(size: 18, weight: .semibold, design: .rounded))
            .frame(height: 25).help(youtube.current.title)
          // Reserve the artist line even when metadata arrives after the queue.
          Text(youtube.current.artist ?? "").foregroundStyle(palette.foreground.opacity(0.75))
            .frame(height: 20)
          if let timeline = youtube.timeline {
            SeekBar(timeline: timeline) { music.sendYouTube("seek", value: $0) }
              .frame(width: controls).id(youtube.token)
          } else {
            Spacer(minLength: 0)
          }
          HStack(spacing: 4) {
            transport(youtube.playing)
            Spacer(minLength: 0)
            likeButton(youtube.liked)
          }.padding(.horizontal, -6).frame(width: controls)
        }.frame(maxWidth: .infinity, alignment: .leading)
        if !youtube.queue.isEmpty {
          Divider()
          queue(youtube.queue).frame(width: queueWidth, alignment: .leading)
        }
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
    }.help(label).accessibilityLabel(label)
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
    }.disabled(liked == nil).opacity(liked == nil ? 0.4 : 1)
      .help(label).accessibilityLabel(label).accessibilityAddTraits(
        liked == true ? .isSelected : [])
  }

  fileprivate func queue(_ tracks: [YouTubeTrack]) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(tr("Up next", "A seguir")).font(.system(size: 12, weight: .semibold))
        .foregroundStyle(palette.accent).frame(height: 20)
      ForEach(tracks.prefix(3).indices, id: \.self) { index in
        let track = tracks[index]
        Button {
          music.sendYouTube("select", value: Double(index))
        } label: {
          HStack(spacing: 10) {
            cover(track.artwork?.image, width: 40, height: 31)
            VStack(alignment: .leading, spacing: 1) {
              Text(track.title).font(.system(size: 13, weight: .semibold))
              if let artist = track.artist {
                Text(artist).font(.system(size: 11)).foregroundStyle(
                  palette.foreground.opacity(0.75))
              }
            }
            Spacer(minLength: 0)
          }.frame(height: 38).padding(.horizontal, 4)
        }.padding(.horizontal, -4)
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
