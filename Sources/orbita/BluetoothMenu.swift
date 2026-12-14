import SwiftUI

struct BluetoothGlyph: View {
  var body: some View {
    ZStack {
      Path { path in
        path.move(to: CGPoint(x: 1, y: 4))
        path.addLine(to: CGPoint(x: 11, y: 14))
        path.addLine(to: CGPoint(x: 6, y: 19))
        path.addLine(to: CGPoint(x: 6, y: 1))
        path.addLine(to: CGPoint(x: 11, y: 6))
        path.addLine(to: CGPoint(x: 1, y: 16))
      }.stroke(style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
        .frame(width: 12, height: 20)
      Path { path in
        path.move(to: CGPoint(x: 5.5, y: 5.5))
        path.addQuadCurve(to: CGPoint(x: 5.5, y: 14.5), control: CGPoint(x: 2, y: 10))
        path.move(to: CGPoint(x: 20.5, y: 5.5))
        path.addQuadCurve(to: CGPoint(x: 20.5, y: 14.5), control: CGPoint(x: 24, y: 10))
      }.stroke(style: StrokeStyle(lineWidth: 1.4, lineCap: .round)).opacity(0.65)
      HStack(spacing: 22) {
        Circle().frame(width: 2, height: 2)
        Circle().frame(width: 2, height: 2)
      }.opacity(0.5)
    }.frame(width: 26, height: 20).accessibilityHidden(true)
  }
}

struct BluetoothMenu: View {
  @Environment(\.barColors) private var palette
  @ObservedObject var bluetooth: Bluetooth
  let pinned: Bool
  let dismiss: () -> Void

  private var connectedCount: Int {
    bluetooth.snapshot?.devices.count(where: \.connected) ?? 0
  }

  private var summary: String {
    guard let snapshot = bluetooth.snapshot else {
      return bluetooth.loading ? tr("Loading…", "Carregando…") : tr("Unavailable", "Indisponível")
    }
    guard snapshot.powered else { return tr("Off", "Desativado") }
    guard !snapshot.devices.isEmpty else {
      return tr("No paired devices", "Nenhum dispositivo emparelhado")
    }
    switch connectedCount {
    case 0: return tr("No devices connected", "Nenhum dispositivo conectado")
    case 1: return tr("1 connected", "1 conectado")
    case let count: return tr("\(count) connected", "\(count) conectados")
    }
  }

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 10) {
        Text("Bluetooth").font(.system(size: 14, weight: .bold, design: .rounded))
          .foregroundStyle(palette.accent).fixedSize()
        if pinned {
          if bluetooth.denied {
            Text(tr("Access denied", "Acesso negado")).foregroundStyle(palette.warning)
          } else if let failed = bluetooth.failed {
            Text(
              failed.connected
                ? tr("Couldn’t disconnect", "Falha ao desconectar")
                : tr("Couldn’t connect", "Falha ao conectar")
            ).foregroundStyle(palette.warning)
          } else if bluetooth.snapshot?.devices.isEmpty == false {
            Text(summary).foregroundStyle(palette.foreground.opacity(0.76))
          }
          Spacer(minLength: 0)
          settings
        } else if let first = bluetooth.snapshot?.spotlight {
          deviceLabel(first)
          if connectedCount > 1 {
            Text("+\(connectedCount - 1)").monospacedDigit().fontWeight(.semibold)
              .padding(.horizontal, 6).frame(height: 22)
              .background(palette.overlay.opacity(0.08), in: Capsule()).fixedSize()
          }
        } else {
          Spacer()
          status
        }
      }.padding(.horizontal, 8).frame(height: pinned ? 40 : 44)
      if pinned {
        if let snapshot = bluetooth.snapshot, !snapshot.devices.isEmpty {
          ScrollView {
            LazyVStack(spacing: 3) {
              ForEach(snapshot.devices) { device in
                HStack(spacing: 10) {
                  deviceLabel(device)
                  if bluetooth.canControl { control(device) }
                }.padding(.horizontal, 8).frame(height: 40)
                  .background(
                    palette.accent.opacity(device.connected ? 0.08 : 0),
                    in: RoundedRectangle(cornerRadius: 11, style: .continuous))
              }
            }
          }.scrollBounceBehavior(.basedOnSize).frame(height: 126)
        } else {
          status.frame(height: 126)
        }
        Spacer(minLength: 0)
      }
    }.frame(maxWidth: 530).frame(height: pinned ? 174 : 44)
      .font(.system(size: 13, weight: .medium, design: .rounded)).lineLimit(1)
      .foregroundStyle(palette.foreground).buttonStyle(Touch())
      .task {
        while !Task.isCancelled {
          await bluetooth.refresh()
          do { try await Task.sleep(for: .seconds(5)) } catch { return }
        }
      }
  }

  private var status: some View {
    let unavailable = bluetooth.snapshot == nil && !bluetooth.loading
    let symbol: String
    if let snapshot = bluetooth.snapshot {
      symbol = snapshot.powered ? "circle.dotted" : "power"
    } else {
      symbol = bluetooth.loading ? "ellipsis" : "exclamationmark.triangle"
    }
    return HStack(spacing: 8) {
      Image(systemName: symbol).font(.system(size: pinned ? 18 : 14, weight: .medium))
        .foregroundStyle(unavailable ? palette.warning : palette.accent)
        .accessibilityHidden(true)
      Text(summary).foregroundStyle(palette.foreground.opacity(0.82))
    }
  }

  private func deviceLabel(_ device: BluetoothDevice) -> some View {
    HStack(spacing: 9) {
      medallion(device)
      Text(verbatim: device.name).fontWeight(device.connected ? .semibold : .medium)
        .foregroundStyle(palette.foreground.opacity(device.connected ? 1 : 0.78))
        .lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
        .help(Text(verbatim: device.name))
        .accessibilityLabel(Text(verbatim: device.name))
        .accessibilityValue(
          device.connected
            ? tr("Connected", "Conectado")
            : tr("Not connected", "Desconectado"))
      if device.connected && !device.batteries.isEmpty {
        HStack(spacing: 8) {
          ForEach(device.batteries, id: \.part) { battery in
            charge(battery)
          }
        }.fixedSize()
      }
    }
  }

  private func medallion(_ device: BluetoothDevice) -> some View {
    ZStack {
      Circle().fill(device.connected ? palette.accent : palette.overlay.opacity(0.07))
        .frame(width: 26, height: 26)
      Image(systemName: device.symbol).resizable().scaledToFit()
        .frame(width: 18, height: 16)
        .foregroundStyle(device.connected ? palette.onAccent : palette.foreground.opacity(0.68))
      if device.connected {
        Circle().strokeBorder(
          LinearGradient(colors: [palette.accent, palette.accent.opacity(0.2)],
            startPoint: .topTrailing, endPoint: .bottomLeading), lineWidth: 1)
        Circle().fill(palette.accent).frame(width: 5, height: 5)
          .background(Circle().fill(palette.background).padding(-1.5))
          .offset(x: 11, y: -11)
      }
    }.frame(width: 32, height: 32).accessibilityHidden(true)
  }

  private func charge(_ battery: BluetoothDevice.Battery) -> some View {
    let (part, spokenPart) = switch battery.part {
    case .device: ("", tr("Battery", "Bateria"))
    case .left: (tr("L", "E"), tr("Left", "Esquerdo"))
    case .right: (tr("R", "D"), tr("Right", "Direito"))
    case .caseUnit: (tr("Case", "Estojo"), tr("Case", "Estojo"))
    }
    let color =
      battery.level <= 10 ? palette.critical : battery.level <= 20 ? palette.warning : palette.graph
    return HStack(spacing: 5) {
      ZStack {
        Circle().stroke(palette.overlay.opacity(0.18), lineWidth: 2.5)
        Circle().trim(from: 0, to: CGFloat(battery.level) / 100)
          .stroke(color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
          .rotationEffect(.degrees(-90))
      }.frame(width: 15, height: 15)
      VStack(alignment: .leading, spacing: 0) {
        if !part.isEmpty {
          Text(part).font(.system(size: 11, weight: .semibold, design: .rounded))
            .foregroundStyle(palette.foreground.opacity(0.76))
        }
        Text("\(battery.level)%")
          .font(.system(size: 12.5, weight: .semibold, design: .rounded)).monospacedDigit()
      }.minimumScaleFactor(0.92).frame(width: 38, alignment: .leading)
    }.accessibilityElement(children: .ignore)
      .accessibilityLabel(spokenPart).accessibilityValue("\(battery.level)%")
  }

  private func control(_ device: BluetoothDevice) -> some View {
    let busy = bluetooth.pending?.id == device.id
    let disconnecting = tr("Disconnecting…", "Desconectando…")
    let label =
      device.connected
      ? (busy ? disconnecting : tr("Disconnect", "Desconectar"))
      : (busy ? tr("Connecting…", "Conectando…") : tr("Connect", "Conectar"))
    return Button {
      Task { await bluetooth.toggle(device) }
    } label: {
      // Size every target to the longest localized state, even before a request starts.
      ZStack {
        Text(disconnecting).hidden().accessibilityHidden(true)
        Text(label)
      }.font(.system(size: 12.5, weight: .semibold, design: .rounded))
        .padding(.horizontal, 9).frame(height: 28)
        .foregroundStyle(device.connected ? palette.foreground : palette.accent)
        .background(
          device.connected ? palette.overlay.opacity(0.07) : palette.accent.opacity(0.12),
          in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }.fixedSize().disabled(bluetooth.pending != nil)
      .accessibilityLabel(Text(verbatim: "\(label) \(device.name)"))
  }

  private var settings: some View {
    Button {
      let target =
        bluetooth.denied
        ? "com.apple.preference.security?Privacy_Bluetooth"
        : "com.apple.BluetoothSettings"
      if let url = URL(string: "x-apple.systempreferences:\(target)") {
        dismiss()
        NSWorkspace.shared.open(url)
      }
    } label: {
      Text(
        bluetooth.denied
          ? tr("Privacy Settings ↗", "Privacidade ↗")
          : tr("Bluetooth Settings ↗", "Ajustes de Bluetooth ↗")
      )
      .font(.system(size: 12.5, weight: .semibold, design: .rounded))
      .foregroundStyle(palette.accent).padding(.horizontal, 5).frame(height: 28)
    }.fixedSize()
  }
}
