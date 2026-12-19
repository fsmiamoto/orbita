import SwiftUI

struct BluetoothGlyph: View {
  var body: some View {
    Path { path in
      path.move(to: CGPoint(x: 1, y: 5))
      path.addLine(to: CGPoint(x: 10.5, y: 14.5))
      path.addLine(to: CGPoint(x: 6, y: 19))
      path.addLine(to: CGPoint(x: 6, y: 1))
      path.addLine(to: CGPoint(x: 10.5, y: 5.5))
      path.addLine(to: CGPoint(x: 1, y: 15))
    }.stroke(style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
      .frame(width: 12, height: 20).accessibilityHidden(true)
  }
}

struct BluetoothMenu: View {
  @Environment(\.barColors) private var palette
  @Environment(\.orbitaReduceMotion) private var reduce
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
    Group {
      if pinned {
        GeometryReader { proxy in
          panel(bluetooth.snapshot?.devices ?? [], width: proxy.size.width)
        }.frame(maxWidth: 800, maxHeight: 174)
      } else {
        HStack(spacing: 10) {
          heading
          if let first = bluetooth.snapshot?.spotlight {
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
        }.padding(.horizontal, 8).frame(maxWidth: 530).frame(height: 44)
      }
    }.font(.system(size: 13, weight: .medium, design: .rounded)).lineLimit(1)
      .foregroundStyle(palette.foreground).buttonStyle(Touch())
      .task {
        while !Task.isCancelled {
          await bluetooth.refresh()
          do { try await Task.sleep(for: .seconds(5)) } catch { return }
        }
      }
  }

  private func panel(_ devices: [BluetoothDevice], width: CGFloat) -> some View {
    let count = width >= 680 && devices.count > 1 ? 2 : 1
    let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: count)
    return VStack(spacing: 0) {
      HStack(spacing: 9) {
        heading
        feedback
        Spacer(minLength: 0)
        settings
      }.padding(.horizontal, 8).frame(height: 38)
      if devices.isEmpty {
        status.frame(height: 126)
      } else {
        ScrollView {
          LazyVGrid(columns: columns, spacing: 3) {
            ForEach(Array(devices.enumerated()), id: \.element.id) { index, device in
              HStack(spacing: 8) {
                deviceLabel(device)
                if bluetooth.canControl { control(device) }
              }.padding(.horizontal, 8).frame(height: 40)
                .background(
                  palette.accent.opacity(device.connected ? 0.09 : 0),
                  in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                )
                .modifier(DeviceEntrance(row: index / count))
            }
          }
          .animation(reduce ? nil : .smooth(duration: 0.24), value: devices.map(\.id))
        }.scrollBounceBehavior(.basedOnSize).frame(height: 126)
      }
    }
  }

  private var heading: some View {
    Text("Bluetooth").font(.system(size: 14, weight: .bold, design: .rounded))
      .foregroundStyle(palette.accent).accessibilityAddTraits(.isHeader)
  }

  @ViewBuilder private var feedback: some View {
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
    let layout =
      pinned
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 3))
      : AnyLayout(HStackLayout(spacing: 9))
    return HStack(spacing: 9) {
      Image(systemName: device.symbol).resizable().scaledToFit()
        .frame(width: 18, height: 18)
        .foregroundStyle(device.connected ? palette.onAccent : palette.foreground.opacity(0.68))
        .frame(width: 28, height: 28)
        .background(device.connected ? palette.accent : palette.overlay.opacity(0.08), in: Circle())
        .accessibilityHidden(true)
      layout {
        Text(verbatim: device.name).fontWeight(device.connected ? .semibold : .medium)
          .foregroundStyle(palette.foreground.opacity(device.connected ? 1 : 0.78))
          .lineLimit(pinned && device.connected && !device.batteries.isEmpty ? 1 : 2)
          .frame(maxWidth: .infinity, alignment: .leading)
          .help(Text(verbatim: device.name))
          .accessibilityValue(
            device.connected ? tr("Connected", "Conectado") : tr("Not connected", "Desconectado"))
        if device.connected && !device.batteries.isEmpty {
          ViewThatFits(in: .horizontal) {
            charges(device, rings: true)
            charges(device, rings: false)
          }.fixedSize(horizontal: !pinned, vertical: true)
        }
      }
    }
  }

  private func charges(_ device: BluetoothDevice, rings: Bool) -> some View {
    HStack(spacing: 7) {
      ForEach(device.batteries, id: \.part) { battery in
        charge(battery, ring: rings)
      }
    }
  }

  private func charge(_ battery: BluetoothDevice.Battery, ring: Bool) -> some View {
    let (part, spokenPart) =
      switch battery.part {
      case .device: ("", tr("Battery", "Bateria"))
      case .left: (tr("L", "E"), tr("Left", "Esquerdo"))
      case .right: (tr("R", "D"), tr("Right", "Direito"))
      case .caseUnit: (tr("Case", "Estojo"), tr("Case", "Estojo"))
      }
    let color =
      battery.level <= 10 ? palette.critical : battery.level <= 20 ? palette.warning : palette.graph
    let level = "\(battery.level)%"
    return HStack(spacing: 4) {
      if ring {
        ZStack {
          Circle().stroke(palette.overlay.opacity(0.18), lineWidth: 2)
          Circle().trim(from: 0, to: CGFloat(battery.level) / 100)
            .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round))
            .rotationEffect(.degrees(-90))
            .animation(reduce ? nil : .smooth(duration: 0.25), value: battery.level)
        }.frame(width: 10, height: 10)
      }
      Text(part.isEmpty ? level : "\(part) \(level)")
        .font(.system(size: 11.5, weight: .medium, design: .rounded)).monospacedDigit()
        .foregroundStyle(ring ? palette.foreground.opacity(0.76) : color)
    }.accessibilityElement(children: .ignore)
      .accessibilityLabel(spokenPart).accessibilityValue(level)
  }

  private func control(_ device: BluetoothDevice) -> some View {
    let busy = bluetooth.pending?.id == device.id
    let disconnect = tr("Disconnect", "Desconectar")
    let label = device.connected ? disconnect : tr("Connect", "Conectar")
    let progress =
      device.connected
      ? tr("Disconnecting…", "Desconectando…") : tr("Connecting…", "Conectando…")
    return Button {
      Task { await bluetooth.toggle(device) }
    } label: {
      ZStack {
        Text(disconnect).hidden().accessibilityHidden(true)
        if busy { ProgressView().controlSize(.small) } else { Text(label) }
      }.font(.system(size: 12, weight: .semibold, design: .rounded))
        .foregroundStyle(device.connected ? palette.foreground : palette.accent)
        .padding(.horizontal, 9).frame(minWidth: 84, minHeight: 27)
        .background(
          device.connected ? palette.overlay.opacity(0.08) : palette.accent.opacity(0.12),
          in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }.fixedSize().disabled(bluetooth.pending != nil)
      .accessibilityLabel(Text(verbatim: "\(busy ? progress : label) \(device.name)"))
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

private struct DeviceEntrance: ViewModifier {
  @Environment(\.orbitaReduceMotion) private var reduce
  @State private var shown = false
  let row: Int

  func body(content: Content) -> some View {
    let visible = shown || reduce || row >= 3
    content.opacity(visible ? 1 : 0.35).offset(y: visible ? 0 : 9)
      .onAppear {
        guard !visible else { return }
        withAnimation(.spring(duration: 0.26, bounce: 0.1).delay(Double(row) * 0.035)) {
          shown = true
        }
      }
  }
}
