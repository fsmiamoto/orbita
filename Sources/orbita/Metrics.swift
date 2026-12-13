import Combine
import CoreWLAN
import Darwin
import IOKit
import IOKit.ps
import SwiftUI

// Only charge history needs to outlive the menu. Bucket existing Samples readings by
// minute, leaving gaps (including sleep) rather than inventing earlier charge levels.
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
        sent: header.ifm_data.ifi_obytes, time: Date.now.timeIntervalSinceReferenceDate)
    }
  }

  private var previous: Counters?
  private(set) var downloads: [Double] = []
  private(set) var upload: Double?

  mutating func record(_ next: Counters?) {
    defer { previous = next }
    guard let old = previous, let next, old.index == next.index,
      next.received >= old.received, next.sent >= old.sent,
      next.time > old.time, next.time - old.time <= 4
    else {
      downloads = []
      upload = nil
      return
    }
    let factor = 8e-6 / (next.time - old.time)
    downloads = Array(downloads.suffix(39)) + [Double(next.received - old.received) * factor]
    upload = Double(next.sent - old.sent) * factor
  }

  var trace: [Int?] {
    let peak = max(1, downloads.max() ?? 0)
    return downloads.map { Int(($0 / peak * 100).rounded()) }
  }
}

struct WirelessLink: Sendable {
  var signal: Int?
  var speed: Int?
  var counters: Traffic.Counters?

  static func title(enabled: Bool?, network: String?, ip: String?) -> String {
    if enabled == false { return tr("Off", "Desativado") }
    if let network, !network.isEmpty, network != "<redacted>" { return network }
    return ip == nil
      ? tr("Unavailable", "Indisponível") : tr("Name unavailable", "Nome indisponível")
  }

  static func read() -> Self {
    guard let interface = CWWiFiClient.shared().interface(), interface.powerOn(),
      let name = interface.interfaceName
    else { return Self() }
    let signal = interface.rssiValue()
    let speed = interface.transmitRate()
    let active = (-127 ... -1).contains(signal) || (0.01...100_000).contains(speed)
    return Self(
      signal: (-127 ... -1).contains(signal) ? signal : nil,
      speed: (0.01...100_000).contains(speed) ? Int(speed.rounded()) : nil,
      counters: active ? Traffic.Counters.read(name) : nil)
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
    case kIOPSCheckBatteryValue: tr("Check Battery", "Verificar bateria")
    case kIOPSPermanentFailureValue: tr("Battery failure", "Falha na bateria")
    case "Service Recommended": tr("Service Recommended", "Manutenção recomendada")
    default: health
    }
  }

  static func read() -> Self {
    guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
      let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
    else { return Self() }
    for source in list {
      guard
        let data = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue()
          as? [String: Any], data[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
        data[kIOPSIsPresentKey] as? Bool != false
      else { continue }
      var result = Self(health: data[kIOPSBatteryHealthKey] as? String)
      let service = IOServiceGetMatchingService(
        kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
      guard service != 0 else { return result }
      defer { IOObjectRelease(service) }
      if let cycles = IORegistryEntryCreateCFProperty(
        service, "CycleCount" as CFString,
        kCFAllocatorDefault, 0)?.takeRetainedValue() as? Int, cycles >= 0
      {
        result.cycles = cycles
      }
      return result
    }
    return Self()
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
  @State private var traffic = Traffic()
  @State private var condition = BatteryCondition()

  private var network: String {
    WirelessLink.title(enabled: data.wifi, network: data.network, ip: data.ip)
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
        HStack(spacing: 22) {
          summary.frame(width: 238, alignment: .leading)
          Divider().frame(height: 134)
          details.frame(maxWidth: .infinity)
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
    .foregroundStyle(palette.foreground).padding(.horizontal, 10).frame(maxWidth: 530).frame(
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
      traffic = Traffic()
      link = WirelessLink()
      while !Task.isCancelled {
        let next = await Task.detached(priority: .utility) { WirelessLink.read() }.value
        guard !Task.isCancelled else { return }
        link = next
        traffic.record(next.counters)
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

  private func headline(_ label: String, _ value: String, _ caption: String) -> some View {
    VStack(alignment: .leading, spacing: 5) {
      Text(label).foregroundStyle(palette.accent)
      Text(value).font(.system(size: 26, weight: .semibold, design: .rounded))
        .minimumScaleFactor(0.72).truncationMode(.middle)
      Text(caption).foregroundStyle(palette.foreground.opacity(0.75))
    }
  }

  private var summary: some View {
    VStack(alignment: .leading, spacing: 13) {
      switch item {
      case .system:
        headline(
          tr("CPU · recent activity", "CPU · atividade recente"), percent(data.cpu),
          "GPU  \(percent(data.gpu))    ·    RAM  \(percent(data.ram))")
        Trace(history: data.history, color: palette.accent).frame(height: 48)
      case .wifi:
        let signal = data.wifi == false ? nil : link.signal
        headline(
          "Wi-Fi · \(signal.map { "\($0) dBm" } ?? "—")", network,
          tr("Download · live", "Download · em tempo real"))
        Trace(history: data.wifi == false ? [] : traffic.trace, color: palette.graph).frame(
          height: 48)
      case .battery:
        headline(
          tr("Battery", "Bateria"), percent(data.battery),
          data.battery == nil
            ? tr("Charge unavailable", "Carga indisponível")
            : tr("Session · 1 min per bar", "Sessão · 1 min por barra"))
        HStack(alignment: .bottom, spacing: 2) {
          ForEach(0..<40, id: \.self) { i in
            let levels = metrics.charge.levels
            let index = i - (40 - levels.count)
            let level = index >= 0 ? levels[index] : nil
            Capsule().fill(level == nil ? Color.clear : palette.graph)
              .frame(height: max(2, CGFloat(level ?? 0) * 0.48))
          }
        }.frame(height: 48, alignment: .bottom)
      default: EmptyView()
      }
    }
  }

  private func row(_ title: String, _ value: String?) -> some View {
    HStack(spacing: 8) {
      Text(title).truncationMode(.middle).foregroundStyle(palette.foreground.opacity(0.78))
      Spacer(minLength: 0)
      Text(value ?? "—").fontWeight(.semibold).minimumScaleFactor(0.82).layoutPriority(1)
    }
  }

  private var details: some View {
    VStack(alignment: .leading, spacing: 10) {
      switch item {
      case .system:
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
      case .wifi:
        row("↓ Download", rate(traffic.downloads.last))
        row("↑ Upload", rate(traffic.upload))
        row(tr("Local IP", "IP local"), data.wifi == false ? nil : data.ip)
        row(tr("Link", "Conexão"), data.wifi == false ? nil : link.speed.map { "\($0) Mbps" })
        Button {
          if let url = URL(string: "x-apple.systempreferences:com.apple.wifi-settings-extension") {
            NSWorkspace.shared.open(url)
          }
        } label: {
          Text(tr("Wi-Fi Settings ↗", "Ajustes de Wi-Fi ↗")).foregroundStyle(palette.accent)
            .padding(
              .vertical, 4)
        }.buttonStyle(Touch())
      case .battery:
        let parts = data.power?.components(separatedBy: " · ") ?? []
        row(tr("Power", "Alimentação"), parts.first)
        row(
          data.isCharging
            ? tr("Est. until full", "Até carga total") : tr("Est. remaining", "Tempo restante"),
          parts.count > 1 ? parts[1] : nil)
        row(tr("Health", "Saúde"), condition.healthLabel)
        row(tr("Cycles", "Ciclos"), condition.cycles.map(String.init))
      default: EmptyView()
      }
    }
  }
}
