import Combine
import CoreLocation
import CoreWLAN
import Darwin
import IOKit.ps
import SwiftUI

// Bucket existing Samples readings by minute, leaving gaps including sleep.
struct ChargeHistory {
  private(set) var levels: [Int?] = []
  private var last: Int?

  mutating func record(_ level: Int?, minute: Int) {
    if let last, minute >= last {
      if minute == last {
        levels.removeLast()
      } else {
        levels += Array(repeating: nil, count: min(39, minute - last - 1))
      }
    } else {
      levels = []
    }
    levels = Array(levels.suffix(39)) + [level]
    last = minute
  }
}

@MainActor final class Metrics: ObservableObject {
  @Published private(set) var charge = ChargeHistory()
  private var subscription: AnyCancellable?

  // The permission dialog can outlive the drawer. Bare executables have no usage description.
  fileprivate lazy var location: CLLocationManager? = {
    guard Bundle.main.object(forInfoDictionaryKey: "NSLocationUsageDescription") != nil,
      Bundle.main.object(forInfoDictionaryKey: "NSLocationWhenInUseUsageDescription") != nil
    else { return nil }
    return CLLocationManager()
  }()

  func start(data: Samples) {
    subscription = data.$battery.sink { [weak self] level in
      self?.charge.record(level, minute: Int(Date.now.timeIntervalSince1970 / 60))
    }
  }
}

struct ProcessLoad: Sendable {
  struct Entry: Sendable {
    let name: String
    let started: UInt64
    let ticks: UInt64
  }
  struct Row: Sendable {
    let name: String
    let percent: Double
  }
  let time: UInt64
  let entries: [Int32: Entry]

  func leaders(since previous: Self) -> [Row] {
    guard time > previous.time else { return [] }
    let elapsed = Double(time - previous.time)
    let rows: [Row] = entries.compactMap { pid, process in
      guard let old = previous.entries[pid], old.started == process.started,
        old.name == process.name, process.ticks > old.ticks
      else { return nil }
      return Row(name: process.name, percent: 100 * Double(process.ticks - old.ticks) / elapsed)
    }
    return Array(rows.sorted { $0.percent > $1.percent }.prefix(3))
  }

  static func read() -> Self {
    // Kernel names only, never argv. Task CPU and mach_absolute_time share a timebase.
    var ids = [Int32](repeating: 0, count: 4096)
    let count = ids.withUnsafeMutableBytes { proc_listallpids($0.baseAddress, Int32($0.count)) }
    var entries: [Int32: Entry] = [:]
    let size = Int32(MemoryLayout<proc_taskallinfo>.size)
    for pid in ids.prefix(max(0, Int(count))) where pid > 0 {
      var task = proc_taskallinfo()
      guard proc_pidinfo(pid, PROC_PIDTASKALLINFO, 0, &task, size) == size else { continue }
      let name = withUnsafeBytes(of: task.pbsd.pbi_name) {
        String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self)
      }
      guard !name.isEmpty else { continue }
      entries[pid] = Entry(
        name: name,
        started: task.pbsd.pbi_start_tvsec * 1_000_000 + task.pbsd.pbi_start_tvusec,
        ticks: task.ptinfo.pti_total_user + task.ptinfo.pti_total_system)
    }
    return Self(time: mach_absolute_time(), entries: entries)
  }
}

struct Traffic: Sendable {
  struct Counters: Sendable {
    let index: UInt32
    let received: UInt64
    let sent: UInt64
    let time: TimeInterval

    static func read(_ name: String) -> Self? {
      let index = if_nametoindex(name)
      guard index > 0 else { return nil }
      // getifaddrs exposes wrapping 32-bit counts on macOS. Request just this link.
      var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, Int32(index)]
      var buffer = [UInt8](repeating: 0, count: 16384)
      var size = buffer.count
      guard sysctl(&mib, 6, &buffer, &size, nil, 0) == 0,
        size >= MemoryLayout<if_msghdr2>.size
      else { return nil }
      let header = buffer.withUnsafeBytes { $0.loadUnaligned(as: if_msghdr2.self) }
      guard header.ifm_type == RTM_IFINFO2, header.ifm_index == index,
        header.ifm_flags & IFF_RUNNING != 0
      else { return nil }
      return Self(
        index: index, received: header.ifm_data.ifi_ibytes,
        sent: header.ifm_data.ifi_obytes,
        time: Double(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)) / 1e9)
    }
  }

  static let capacity = 40
  struct Sample: Sendable {
    let time: TimeInterval
    let download: Double
    let upload: Double
  }

  private var previous: Counters?
  private(set) var samples: [Sample] = []

  // The newest reading is always in the rightmost column, even during warmup.
  func sample(at column: Int) -> Sample? {
    let index = column - (Self.capacity - samples.count)
    return samples.indices.contains(index) ? samples[index] : nil
  }

  mutating func record(_ next: Counters?) {
    defer { previous = next }
    guard let old = previous, let next, old.index == next.index,
      next.received >= old.received, next.sent >= old.sent,
      next.time > old.time, next.time - old.time <= 4
    else {
      samples = []
      return
    }
    let factor = 8e-6 / (next.time - old.time)
    if samples.count == Self.capacity { samples.removeFirst() }
    samples.append(
      Sample(
        time: next.time, download: Double(next.received - old.received) * factor,
        upload: Double(next.sent - old.sent) * factor))
  }
}

private struct TrafficChart: View {
  @Environment(\.barColors) private var palette
  @Environment(\.orbitaReduceMotion) private var reduce
  let traffic: Traffic
  @Binding var column: Int?

  var body: some View {
    GeometryReader { frame in
      let step = frame.size.width / CGFloat(Traffic.capacity)
      // Slide one sample into place. Keep columns fixed while inspecting a reading.
      let tick = reduce ? nil : traffic.samples.last?.time
      Color.clear.keyframeAnimator(initialValue: 1.0, trigger: tick) {
        [column, reduce, palette, traffic] _, phase in
        let progress = column == nil && !reduce ? CGFloat(phase) : 1
        Canvas { context, size in
          let middle = size.height * 0.58
          let grid = StrokeStyle(lineWidth: 1, dash: [2, 3])
          for column in [0, 9, 19, 29, 39] {
            var line = Path()
            let x = (CGFloat(column) + 0.5) * step
            line.move(to: CGPoint(x: x, y: 0))
            line.addLine(to: CGPoint(x: x, y: size.height))
            context.stroke(line, with: .color(palette.overlay.opacity(0.12)), style: grid)
          }

          let peakDown = max(1, traffic.samples.map(\.download).max() ?? 0)
          let peakUp = max(1, traffic.samples.map(\.upload).max() ?? 0)
          var down = Path()
          var up = Path()
          let radius = CGSize(width: min(2, step * 0.25), height: 2)
          for (i, sample) in traffic.samples.enumerated() {
            let last = i == traffic.samples.count - 1
            let slot = Traffic.capacity - traffic.samples.count + i + 1
            let x = (CGFloat(slot) - progress) * step
            let scale = last ? progress : 1
            let d = max(1.5, (middle - 2) * CGFloat(sample.download / peakDown) * scale)
            let u = max(1.5, (size.height - middle - 2) * CGFloat(sample.upload / peakUp) * scale)
            down.addRoundedRect(
              in: CGRect(
                x: x + step * 0.15, y: middle - d - 2,
                width: step * 0.7, height: d), cornerSize: radius)
            up.addRoundedRect(
              in: CGRect(
                x: x + step * 0.15, y: middle + 2,
                width: step * 0.7, height: u), cornerSize: radius)
          }
          context.fill(down, with: .color(palette.graph))
          context.fill(up, with: .color(palette.accent))
          if let column, traffic.sample(at: column) != nil {
            let mark = CGRect(x: CGFloat(column) * step, y: 0, width: step, height: size.height)
            context.stroke(Path(mark), with: .color(palette.foreground), lineWidth: 1)
          }
        }.clipped()
      } keyframes: { _ in
        MoveKeyframe(0)
        CubicKeyframe(1, duration: 0.23)
      }.contentShape(Rectangle())
        .onContinuousHover { phase in
          switch phase {
          case .active(let point):
            column = min(Traffic.capacity - 1, max(0, Int(point.x / max(1, step))))
          case .ended: column = nil
          }
        }
    }.accessibilityHidden(true)
  }
}

struct WirelessLink: Sendable {
  enum NameAction { case request, settings }

  var ssid: String?
  var signal: Int?
  var speed: Int?

  private var network: String? {
    guard let ssid, !ssid.isEmpty, ssid != "<redacted>" else { return nil }
    return ssid
  }

  private func connected(ip: String?) -> Bool {
    ip != nil || signal != nil || speed != nil
  }

  func title(enabled: Bool?, ip: String?) -> String {
    if enabled == false { return tr("Off", "Desativado") }
    if let network { return network }
    return connected(ip: ip)
      ? tr("Name unavailable", "Nome indisponível") : tr("Unavailable", "Indisponível")
  }

  func nameAction(enabled: Bool?, ip: String?, authorization: CLAuthorizationStatus?) -> NameAction?
  {
    guard enabled == true, network == nil, connected(ip: ip) else { return nil }
    switch authorization {
    case .notDetermined: return .request
    case .denied: return .settings
    default: return nil
    }
  }

  static func read() -> Self {
    guard let interface = CWWiFiClient.shared().interface(), interface.powerOn()
    else { return Self() }
    let signal = interface.rssiValue()
    let speed = interface.transmitRate()
    return Self(
      ssid: interface.ssid(),
      signal: (-127 ... -1).contains(signal) ? signal : nil,
      speed: (0.01...100_000).contains(speed) ? Int(speed.rounded()) : nil)
  }
}

struct BatteryCondition: Sendable {
  var health: String?
  var cycles: Int?

  var healthLabel: String? {
    switch health {
    case kIOPSGoodValue: tr("Good", "Boa")
    case kIOPSFairValue: tr("Fair", "Regular")
    case kIOPSPoorValue: tr("Poor", "Ruim")
    case kIOPSPermanentFailureValue: tr("Battery failure", "Falha na bateria")
    case "Service Recommended": tr("Service Recommended", "Manutenção recomendada")
    default: nil
    }
  }

  // IOPS can return "Check Battery" even when System Information reports "Good".
  static func read() -> Self {
    guard let json = command("/usr/sbin/system_profiler", ["SPPowerDataType", "-json"]) else {
      return Self()
    }
    return parse(json)
  }

  static func parse(_ json: String) -> Self {
    guard let report = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any],
      let sources = report["SPPowerDataType"] as? [[String: Any]],
      let battery = sources.first(where: { $0["_name"] as? String == "spbattery_information" }),
      let info = battery["sppower_battery_health_info"] as? [String: Any]
    else { return Self() }
    let cycles = info["sppower_battery_cycle_count"] as? Int
    return Self(
      health: info["sppower_battery_health"] as? String,
      cycles: cycles.flatMap { $0 >= 0 ? $0 : nil })
  }
}

struct MetricsMenu: View {
  @Environment(\.barColors) private var palette
  let item: Widget
  @ObservedObject var data: Samples
  @ObservedObject var metrics: Metrics
  let pinned: Bool
  @State private var processes: [ProcessLoad.Row]?
  @State private var link = WirelessLink()
  @Environment(\.orbitaReduceMotion) private var reduce
  @State private var revealed = false
  @State private var column: Int?
  @State private var condition = BatteryCondition()

  private var network: String {
    link.title(enabled: data.wifi, ip: data.ip)
  }
  private func percent(_ n: Int?) -> String { n.map { "\($0)%" } ?? "—" }
  private func rate(_ n: Double?) -> String {
    guard let n, data.wifi != false else { return "—" }
    if n > 0 && n < 0.1 { return "<\(oneDecimal(0.1)) Mbps" }
    return "\(oneDecimal(n)) Mbps"
  }

  var body: some View {
    Group {
      if pinned {
        switch item {
        case .wifi: wifiPanel
        case .battery: batteryPanel
        default: processesPanel
        }
      } else {
        HStack(spacing: 14) {
          Label(
            item.title,
            systemImage: item == .system
              ? "cpu"
              : item == .wifi
                ? "wifi"
                : Widget.batterySymbol(level: data.battery ?? 75, isCharging: data.isCharging)
          )
          .foregroundStyle(palette.accent).fontWeight(.semibold).fixedSize()
          Spacer(minLength: 0)
          switch item {
          case .system:
            Text("CPU \(percent(data.cpu))    GPU \(percent(data.gpu))    RAM \(percent(data.ram))")
          case .wifi:
            Text(network).truncationMode(.middle)
            if data.wifi != false, let signal = link.signal { Text("\(signal) dBm").fixedSize() }
          case .battery:
            Text(
              "\(percent(data.battery))   ·   \(data.power ?? tr("Unavailable", "Indisponível"))")
          default: EmptyView()
          }
        }
      }
    }
    .lineLimit(1).font(.system(size: 14, weight: .medium)).monospacedDigit()
    .foregroundStyle(palette.foreground).padding(.horizontal, 10)
    .frame(maxWidth: pinned && item != .system ? 752 : 530).frame(
      height: pinned ? 174 : 44
    )
    .task(id: item == .wifi || pinned ? item : nil) { await refresh() }
  }

  private func refresh() async {
    switch item {
    case .system where pinned:
      processes = nil
      var last = await Task.detached(priority: .utility) { ProcessLoad.read() }.value
      while !Task.isCancelled {
        do { try await Task.sleep(for: .seconds(1)) } catch { return }
        let old = last
        let (next, rows) = await Task.detached(priority: .utility) {
          let sample = ProcessLoad.read()
          return (sample, sample.leaders(since: old))
        }.value
        guard !Task.isCancelled else { return }
        processes = rows
        last = next
      }
    case .wifi:
      link = WirelessLink()
      while !Task.isCancelled {
        let next = await Task.detached(priority: .utility) { WirelessLink.read() }.value
        guard !Task.isCancelled else { return }
        link = next
        try? await Task.sleep(for: .seconds(1))
      }
    case .battery where pinned:
      condition = BatteryCondition()
      while !Task.isCancelled {
        let next = await Task.detached(priority: .utility) { BatteryCondition.read() }.value
        guard !Task.isCancelled else { return }
        condition = next
        try? await Task.sleep(for: .seconds(60))
      }
    default: break
    }
  }

  private func headline(_ value: String) -> some View {
    Text(value).font(.system(size: 26, weight: .semibold, design: .rounded))
      .minimumScaleFactor(0.72).truncationMode(.middle).help(value)
  }

  private func networkButton(_ action: WirelessLink.NameAction) -> some View {
    Button {
      switch action {
      case .request:
        // The panel is nonactivating. Bring the app forward for the system prompt.
        NSApp.activate()
        metrics.location?.requestWhenInUseAuthorization()
      case .settings:
        let pane = "com.apple.settings.PrivacySecurity.extension?Privacy_LocationServices"
        if let url = URL(string: "x-apple.systempreferences:\(pane)") {
          NSWorkspace.shared.open(url)
        }
      }
    } label: {
      Label(
        action == .request
          ? tr("Show network name", "Mostrar rede")
          : tr("Location Settings ↗", "Localização ↗"),
        systemImage: "location"
      )
      .font(.system(size: 15, weight: .semibold, design: .rounded))
      .minimumScaleFactor(0.76).foregroundStyle(palette.accent)
      .padding(.horizontal, 7).frame(height: 31)
      .background(palette.accent.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
    }.buttonStyle(Touch())
  }

  private var wifiPanel: some View {
    GeometryReader { frame in
      let width = frame.size.width
      let compact = width < 620
      let enabled = data.wifi != false
      let traffic = data.traffic
      let signal = enabled ? link.signal : nil
      HStack(spacing: compact ? 14 : 28) {
        VStack(alignment: .leading, spacing: 5) {
          Text("Wi-Fi · \(signal.map { "\($0) dBm" } ?? "—")").foregroundStyle(palette.accent)
          if let action = link.nameAction(
            enabled: data.wifi, ip: data.ip, authorization: metrics.location?.authorizationStatus)
          {
            networkButton(action)
          } else {
            headline(network)
          }
          Text(tr("Local IP", "IP local")).foregroundStyle(.secondary).padding(.top, 8)
          Text(enabled ? data.ip ?? "—" : "—").fontWeight(.semibold)
        }.frame(width: max(150, width * 0.28), alignment: .leading)
        VStack(spacing: 8) {
          let latest = traffic.samples.last
          let reading = column.flatMap(traffic.sample(at:)) ?? latest
          HStack(spacing: 4) {
            Text("↓ \(rate(reading?.download))").foregroundStyle(palette.graph)
            Spacer(minLength: 0)
            Text("↑ \(rate(reading?.upload))").foregroundStyle(palette.accent)
          }.font(.system(size: compact ? 13 : 15, weight: .semibold, design: .rounded))
            .minimumScaleFactor(0.72)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
              "Download \(rate(reading?.download)), Upload \(rate(reading?.upload))")
          TrafficChart(traffic: enabled ? traffic : Traffic(), column: $column)
            .frame(height: 86).overlay {
              if !enabled || latest == nil {
                Text(
                  enabled && (signal != nil || data.ip != nil)
                    ? tr("Sampling…", "Coletando…") : "—"
                ).foregroundStyle(.secondary)
              }
            }
          HStack {
            if enabled, let latest, let first = traffic.sample(at: 0) {
              Text("−\(Int((latest.time - first.time).rounded())) s")
            }
            Spacer()
            if enabled, let latest, let reading, latest.time > reading.time {
              Text("−\(Int((latest.time - reading.time).rounded())) s")
                .foregroundStyle(palette.foreground)
              Spacer()
            } else if enabled, !compact, let latest, let middle = traffic.sample(at: 19),
              traffic.samples.count == Traffic.capacity
            {
              Text("−\(Int((latest.time - middle.time).rounded())) s")
              Spacer()
            }
            Text(tr("Now", "Agora"))
          }.font(.system(size: 11, weight: .medium, design: .monospaced)).foregroundStyle(
            .secondary)
        }
        VStack(alignment: .trailing, spacing: 5) {
          Text(tr("Link speed", "Velocidade")).foregroundStyle(.secondary)
          Text(enabled ? link.speed.map { "\($0) Mbps" } ?? "—" : "—").fontWeight(.semibold)
          Button {
            if let url = URL(string: "x-apple.systempreferences:com.apple.wifi-settings-extension")
            {
              NSWorkspace.shared.open(url)
            }
          } label: {
            Text(tr("Wi-Fi Settings ↗", "Ajustes de Wi-Fi ↗"))
              .foregroundStyle(palette.accent).padding(.vertical, 4)
          }.buttonStyle(Touch())
        }.frame(width: compact ? 118 : 135, alignment: .trailing)
      }.minimumScaleFactor(0.82).frame(height: frame.size.height)
    }
  }

  private var batteryPanel: some View {
    let parts = data.power?.components(separatedBy: " · ") ?? []
    return GeometryReader { frame in
      let width = frame.size.width
      let compact = width < 620
      HStack(spacing: compact ? 14 : 32) {
        let show = revealed || reduce
        ChargeDial(level: Double(data.battery ?? 0) * (show ? 1 : 0))
          .animation(reduce ? nil : .easeOut(duration: 0.44), value: show)
          .aspectRatio(1, contentMode: .fit).overlay {
            Text(percent(data.battery)).font(.system(size: 32, weight: .semibold, design: .rounded))
              .minimumScaleFactor(0.5).padding(.horizontal, 16)
              .accessibilityLabel(Widget.battery.title).accessibilityValue(percent(data.battery))
          }.frame(width: min(144, width * 0.2))
        VStack(alignment: .leading, spacing: 7) {
          headline(parts.first ?? Widget.battery.title)
          Text(
            data.battery == nil
              ? tr("Charge unavailable", "Carga indisponível")
              : tr("Session · 1 min per bar", "Sessão · 1 min por barra")
          )
          .foregroundStyle(.secondary).minimumScaleFactor(0.75)
          HStack(alignment: .bottom, spacing: compact ? 2 : 3) {
            ForEach(0..<40, id: \.self) { i in
              let levels = metrics.charge.levels
              let index = i - (40 - levels.count)
              let level = index >= 0 ? levels[index] : nil
              Capsule().fill(
                level == nil
                  ? palette.overlay.opacity(0.17)
                  : palette.graph.opacity(0.38 + 0.62 * Double(i) / 39)
              )
              .frame(height: max(2, CGFloat(level ?? 0) * 0.58))
              .scaleEffect(y: show ? 1 : 0.06, anchor: .bottom)
              .animation(
                reduce
                  ? nil
                  : .spring(duration: 0.27, bounce: 0.14)
                    .delay(Double(max(0, index)) * 0.005), value: show)
            }
          }.frame(height: 58, alignment: .bottom).padding(.top, 6)
        }
        Divider().frame(height: 134)
        VStack(spacing: 10) {
          row(
            data.isCharging
              ? tr("Est. until full", "Até carga total") : tr("Est. remaining", "Tempo restante"),
            parts.count > 1 ? parts[1] : nil)
          if let health = condition.healthLabel { row(tr("Health", "Saúde"), health) }
          if let cycles = condition.cycles { row(tr("Cycles", "Ciclos"), String(cycles)) }
        }.frame(width: max(158, width * 0.33))
      }.frame(height: frame.size.height)
    }.frame(maxWidth: 724)
      .onAppear { revealed = true }
  }

  private var processesPanel: some View {
    HStack(spacing: 22) {
      PulseHistory(data: data).frame(width: 238, alignment: .leading)
      Divider().frame(height: 134)
      VStack(alignment: .leading, spacing: 10) {
        HStack {
          Text(tr("Top CPU", "Mais CPU"))
          Spacer()
          Text(tr("% of one core", "% de um núcleo"))
        }.foregroundStyle(palette.accent)
        if let processes, !processes.isEmpty {
          ForEach(processes.indices, id: \.self) { i in
            row(processes[i].name, oneDecimal(processes[i].percent))
          }
        } else {
          Text(processes == nil ? tr("Sampling…", "Coletando…") : tr("Unavailable", "Indisponível"))
            .foregroundStyle(.secondary)
        }
      }.frame(maxWidth: .infinity)
    }
  }

  private func row(_ title: String, _ value: String?) -> some View {
    HStack(spacing: 8) {
      Text(title).truncationMode(.middle).foregroundStyle(palette.foreground.opacity(0.78))
      Spacer(minLength: 0)
      Text(value ?? "—").fontWeight(.semibold).minimumScaleFactor(0.82).layoutPriority(1)
    }
  }
}

private struct ChargeDial: View, Animatable {
  @Environment(\.barColors) private var palette
  nonisolated var level: Double
  nonisolated var animatableData: Double {
    get { level }
    set { level = newValue }
  }

  var body: some View {
    Canvas { context, size in
      let radius = size.width / 2
      context.translateBy(x: radius, y: radius)
      var tick = Path()
      tick.move(to: CGPoint(x: 0, y: -radius * 0.91))
      tick.addLine(to: CGPoint(x: 0, y: -radius * 0.76))
      for i in 0..<60 {
        let lit = i < Int((level * 0.6).rounded())
        context.stroke(
          tick, with: .color(lit ? palette.graph : palette.overlay.opacity(0.2)),
          style: StrokeStyle(lineWidth: radius * 0.046, lineCap: .round))
        context.rotate(by: .degrees(6))
      }
    }
  }
}
