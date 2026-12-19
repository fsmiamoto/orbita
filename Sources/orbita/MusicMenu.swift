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

extension MusicTrack {
  fileprivate var status: String {
    switch isPlaying {
    case true?: tr("Now playing", "Tocando agora")
    case false?: tr("Paused", "Em pausa")
    case nil: tr("Music", "Música")
    }
  }
}

struct MusicMenu: View {
  @Environment(\.barColors) private var palette
  @Environment(\.orbitaReduceMotion) private var reduceMotion
  @State private var likePulse = 0
  @ObservedObject var music: Music
  let pinned: Bool

  private var hue: CGFloat? { music.display.artwork?.hue }

  private var accent: Color {
    guard pinned, let hue else { return palette.accent }
    return palette.scheme == .light
      ? Color(hue: hue, saturation: 0.8, brightness: 0.4)
      : Color(hue: hue, saturation: 0.42, brightness: 1)
  }

  var body: some View {
    content.font(.system(size: 14, weight: .medium)).lineLimit(1)
      .foregroundStyle(palette.foreground).buttonStyle(Touch())
      .frame(maxWidth: .infinity).frame(height: pinned ? 174 : 44)
  }

  @ViewBuilder private var content: some View {
    switch music.display.state {
    case .idle: message(tr("Nothing playing", "Nada tocando"))
    case .unavailable: message(tr("Playback unavailable", "Reprodução indisponível"))
    case .track(let track):
      if pinned {
        player(track, youtube: music.youtube).frame(maxWidth: music.youtube == nil ? 560 : 764)
      } else {
        HStack(spacing: 14) {
          cover(music.display.artwork, side: 28)
          Text(track.title).fontWeight(.semibold).accessibilityValue(track.status)
          if let artist = track.artist {
            Text(artist).font(.system(size: 13)).foregroundStyle(palette.foreground.opacity(0.75))
          }
          Spacer(minLength: 0)
          if let timeline = music.display.timeline {
            progress(timeline).frame(width: 190)
          }
        }.frame(maxWidth: 764)
      }
    }
  }

  private func message(_ text: String) -> some View {
    HStack(spacing: 10) {
      Image(systemName: "music.note").foregroundStyle(palette.accent)
      Text(text).foregroundStyle(.secondary)
      if pinned && music.youtubeAvailable { pinButton(compact: false) }
    }
  }

  private func cover(_ art: CoverArt?, side: CGFloat) -> some View {
    let shape = RoundedRectangle(cornerRadius: min(12, side / 8), style: .continuous)
    return ZStack {
      if let image = art?.image {
        Image(decorative: image, scale: 1).resizable().scaledToFill()
      } else {
        palette.accent.opacity(0.14).overlay {
          Image(systemName: "music.note").font(.system(size: side * 0.4))
            .foregroundStyle(palette.accent)
        }
      }
    }.frame(width: side, height: side).clipShape(shape)
      .overlay(shape.strokeBorder(palette.overlay.opacity(0.12)))
      .animation(reduceMotion ? nil : .easeOut(duration: 0.11), value: art?.image != nil)
      .accessibilityHidden(true)
  }

  // Only the cover and metadata change identity. Keep every control in place.
  private func trackLayer(_ title: String, @ViewBuilder content: () -> some View) -> some View {
    ZStack(alignment: .leading) {
      content().id(title)
        .transition(
          reduceMotion
            ? .identity
            : .asymmetric(
              insertion: .opacity.combined(with: .offset(x: 6)),
              removal: .opacity.combined(with: .offset(x: -4))))
    }.animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: title)
  }

  private func player(_ track: MusicTrack, youtube: YouTubeSnapshot?) -> some View {
    GeometryReader { frame in
      let width = frame.size.width
      let gap = min(23, max(10, (width - 420) / 14))
      // Reserve the queue even while it loads, so play, like and seek never move.
      let queueWidth = min(266, width * 0.35)
      let playerWidth = youtube == nil ? width : width - queueWidth - 2 * gap - 1
      let side = min(110, playerWidth - gap - 188)
      let controls = playerWidth - (side >= 64 ? side + gap : 0)
      HStack(spacing: gap) {
        if side >= 64 {
          trackLayer(track.title) {
            cover(music.display.artwork, side: side)
          }.allowsHitTesting(false)
        }
        VStack(alignment: .leading, spacing: 4) {
          HStack(spacing: 5) {
            if youtube != nil {
              Image(systemName: "play.circle").foregroundStyle(.white)
                .background(.red, in: Circle()).font(.system(size: 15, weight: .medium))
                .accessibilityHidden(true)
              Text("YouTube Music").foregroundStyle(accent)
            } else {
              Text(
                music.changingTrack
                  ? tr("Changing tracks…", "Trocando faixa…")
                  : music.commandFailed ? tr("Command failed", "Falha no comando") : track.status
              )
              .foregroundStyle(
                music.commandFailed && !music.changingTrack ? palette.warning : accent)
            }
            Spacer(minLength: 0)
            if music.youtubeAvailable { pinButton(compact: true) }
          }.font(.system(size: 12, weight: .semibold)).frame(width: controls, height: 23)
          HStack(spacing: 8) {
            trackLayer(track.title) {
              VStack(alignment: .leading, spacing: 2) {
                Text(track.title).font(.system(size: 21, weight: .semibold))
                  .minimumScaleFactor(0.72).allowsTightening(true)
                  .frame(height: 25).help(track.title)
                Text([track.artist, track.album].compactMap { $0 }.joined(separator: " · "))
                  .foregroundStyle(palette.foreground.opacity(0.75)).frame(height: 17)
              }
            }.frame(maxWidth: .infinity, alignment: .leading)
            if let youtube { likeButton(youtube.liked) }
          }.frame(width: controls)
          Group {
            if let youtube, let timeline = youtube.timeline {
              SeekBar(timeline: timeline, accent: accent) { music.sendYouTube("seek", value: $0) }
                .id(youtube.token)
            } else if let timeline = music.display.timeline {
              progress(timeline)
            } else {
              Color.clear
            }
          }.frame(width: controls, height: 18)
          HStack(spacing: 6) {
            transport(track.isPlaying)
          }.frame(width: controls)
        }
        if let youtube, !youtube.queue.isEmpty {
          Divider().frame(height: 120)
          queue(youtube.queue, current: track.title)
            .frame(width: queueWidth, height: 142, alignment: .topLeading)
        }
      }
    }.frame(height: 142)
  }

  private func transport(_ playing: Bool?) -> some View {
    let toggle: (icon: String, label: String) =
      switch playing {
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

  private func progress(_ timeline: PlaybackTimeline) -> some View {
    TimelineView(.animation(minimumInterval: 1, paused: timeline.rate == 0)) { tick in
      let fraction = timeline.fraction(at: tick.date)
      HStack(spacing: 10) {
        Text(playbackClock(timeline.duration * fraction))
        Capsule().fill(palette.foreground.opacity(0.2))
          .overlay { Capsule().fill(accent).scaleEffect(x: fraction, anchor: .leading) }
          .frame(height: 4)
        Text(playbackClock(timeline.duration))
      }.font(.system(size: 11, weight: .medium)).monospacedDigit()
        .foregroundStyle(palette.foreground.opacity(0.75))
        .accessibilityElement()
        .accessibilityLabel(tr("Playback progress", "Progresso da reprodução"))
        .accessibilityValue("\(Int((fraction * 100).rounded()))%")
    }
  }

  private var onAccent: Color {
    guard hue != nil else { return palette.onAccent }
    return palette.scheme == .light ? .white : .black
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
        .contentTransition(
          reduceMotion || !primary
            ? .identity : .symbolEffect(.replace.magic(fallback: .replace), options: .speed(1.8))
        )
        .foregroundStyle(primary ? onAccent : palette.foreground)
        .frame(width: 40, height: 40)
        .background(primary ? accent : .clear, in: Circle())
    }.accessibilityLabel(label)
  }
}

extension MusicMenu {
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
        .foregroundStyle(locked ? accent : palette.foreground.opacity(0.8))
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
      if !reduceMotion { likePulse += 1 }
      music.sendYouTube("like")
    } label: {
      Image(systemName: liked == true ? "hand.thumbsup.fill" : "hand.thumbsup")
        .symbolEffect(.bounce, options: .speed(1.8), value: likePulse)
        .foregroundStyle(liked == true ? accent : palette.foreground)
        .font(.system(size: 17)).frame(width: 32, height: 32)
    }.disabled(liked == nil).opacity(liked == nil ? 0.4 : 1)
      .help(label).accessibilityLabel(label).accessibilityAddTraits(
        liked == true ? .isSelected : [])
  }

  fileprivate func queue(_ tracks: [YouTubeTrack], current: String) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(tr("Up next", "A seguir")).font(.system(size: 12, weight: .semibold))
        .foregroundStyle(accent).frame(height: 16)
      ScrollViewReader { proxy in
        ScrollView(.vertical) {
          VStack(alignment: .leading, spacing: 2) {
            ForEach(tracks.indices, id: \.self) { index in
              let track = tracks[index]
              Button {
                music.sendYouTube("select", value: Double(index))
              } label: {
                HStack(spacing: 10) {
                  cover(track.artwork, side: 32)
                  VStack(alignment: .leading, spacing: 1) {
                    Text(track.title).font(.system(size: 13, weight: .semibold))
                    if let artist = track.artist {
                      Text(artist).font(.system(size: 11)).foregroundStyle(
                        palette.foreground.opacity(0.75))
                    }
                  }
                  Spacer(minLength: 0)
                }.frame(maxWidth: .infinity, alignment: .leading)
                  .frame(height: 38).padding(.horizontal, 3)
              }.help(tr("Play ", "Reproduzir ") + track.title)
                .id(index)
            }
          }.frame(maxWidth: .infinity, alignment: .leading)
        }.scrollIndicators(.automatic)
          .frame(maxHeight: .infinity)
          .onChange(of: current) { _, _ in
            proxy.scrollTo(0, anchor: .top)
          }
      }
    }
    .frame(maxHeight: .infinity, alignment: .topLeading)
  }
}

private func playbackClock(_ seconds: Double) -> String {
  guard seconds.isFinite, (0..<1e9).contains(seconds) else { return "—" }
  return Duration.seconds(seconds.rounded(.down)).formatted(.time(pattern: .minuteSecond))
}

private struct SeekBar: View {
  @Environment(\.barColors) private var palette
  @GestureState private var dragging: Double?
  let timeline: PlaybackTimeline
  let accent: Color
  let seek: (Double) -> Void

  var body: some View {
    TimelineView(.animation(minimumInterval: 1, paused: timeline.rate == 0)) { tick in
      let fraction = dragging ?? timeline.fraction(at: tick.date)
      let elapsed = fraction * timeline.duration
      HStack(spacing: 10) {
        Text(playbackClock(elapsed))
        GeometryReader { frame in
          let width = max(1, frame.size.width)
          let position = fraction * width
          ZStack(alignment: .leading) {
            Capsule().fill(palette.foreground.opacity(0.18)).frame(width: width, height: 4)
            Capsule().fill(accent).frame(width: position, height: 4)
            Circle().fill(accent).frame(width: 10, height: 10).offset(x: position - 5)
          }.frame(height: frame.size.height)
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
        Text(playbackClock(timeline.duration))
      }.font(.system(size: 11, weight: .medium)).monospacedDigit()
        .foregroundStyle(palette.foreground.opacity(0.8))
        .accessibilityElement()
        .accessibilityLabel(tr("Playback position", "Posição da reprodução"))
        .accessibilityValue(playbackClock(elapsed) + " / " + playbackClock(timeline.duration))
        .accessibilityAdjustableAction { direction in
          seek(max(0, min(timeline.duration, elapsed + (direction == .increment ? 5 : -5))))
        }
    }.frame(height: 18)
  }
}
