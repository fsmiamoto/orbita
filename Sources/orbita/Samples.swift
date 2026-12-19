import AudioToolbox
import Combine
import CoreAudio
import CoreWLAN
import Darwin
import Foundation
import IOKit
import IOKit.ps
import SystemConfiguration

enum Severity: Int, Sendable { case normal, warning, critical }

struct LoadMonitor {
  private var highSince: TimeInterval?
  private var last: TimeInterval?

  mutating func update(cpu: Int?, gpu: Int?, pressure: Bool, at now: TimeInterval) -> Severity {
    // Don't count a sleep or a missed stretch of polling as sustained load.
    if let last, now - last > 2.5 { highSince = nil }
    last = now
    if max(cpu ?? 0, gpu ?? 0) < 80 {
      highSince = nil
    } else if highSince == nil {
      highSince = now
    }
    if pressure { return .critical }
    guard let highSince else { return .normal }
    return now - highSince >= 20 ? .critical : .warning
  }
}

struct AudioOutput: Equatable, Sendable {
  let id: AudioObjectID
  let uid: String
  let name: String
}

struct AudioRoutes: Sendable {
  var input: String?
  var outputs: [AudioOutput] = []
}

protocol AudioRouting: Sendable {
  func routes() -> AudioRoutes
  func current() -> AudioSnapshot
  func setDefault(_ id: AudioObjectID) -> Bool
  func setMuted(_ muted: Bool, on id: AudioObjectID) -> Bool
}

struct AudioSnapshot: Sendable {
  var device: AudioObjectID?
  var output: String?
  var adjustable = false
  var volume: Int?
  var muted: Bool?
  var uid: String?
  var canMute = false
  var transport: UInt32?
}

@MainActor final class Samples: ObservableObject {
  @Published private(set) var cpu: Int?
  @Published private(set) var gpu: Int?
  @Published private(set) var ram: Int?
  @Published private(set) var history: [Int?] = []
  private(set) var historyTimes: [TimeInterval?] = []
  @Published private(set) var severity: Severity = .normal
  @Published private(set) var battery: Int?
  @Published private(set) var isCharging = false
  @Published private(set) var power: String?
  @Published private(set) var ip: String?
  @Published private(set) var wifi: Bool?
  private var wifiInterface: String?
  private(set) var traffic = Traffic()
  @Published private var audio = AudioSnapshot()
  var output: String? { audio.output }
  var volume: Int? { audio.volume }
  var muted: Bool? { audio.muted }
  var canMute: Bool { audio.canMute && muted != nil && audio.uid?.isEmpty == false }
  var transport: UInt32? { audio.transport }
  var device: AudioObjectID? { audio.device }
  var outputUID: String? { audio.uid }
  var adjustable: Bool { audio.adjustable && audio.uid?.isEmpty == false }

  private var started = false
  private var monitor = LoadMonitor()
  private let writeVolume: ((Int) -> Void)?
  private let routing: any AudioRouting
  private enum AudioChange { case route, mute }
  @Published private var change: AudioChange?
  var switchingOutput: Bool { change == .route }
  var changingAudio: Bool { change != nil }
  private var routeRevision = 0
  private let hardwareQueue = DispatchQueue(label: "orbita.volume")
  private(set) var request = 0

  func recordAudio(_ snapshot: AudioSnapshot, revision: Int) {
    guard !changingAudio, revision >= routeRevision else { return }
    var next = snapshot
    if revision != request {
      next.volume = device == snapshot.device && outputUID == snapshot.uid ? volume : nil
    }
    audio = next
  }

  init(routing: any AudioRouting = Audio(), writeVolume: ((Int) -> Void)? = nil) {
    self.routing = routing
    self.writeVolume = writeVolume
  }

  func audioRoutes() async -> AudioRoutes {
    await withCheckedContinuation { reply in
      hardwareQueue.async { [routing] in reply.resume(returning: routing.routes()) }
    }
  }

  func isCurrent(_ target: AudioOutput) -> Bool {
    device == target.id && audio.uid == target.uid
  }

  func selectOutput(_ target: AudioOutput) async -> Bool {
    guard !isCurrent(target) else { return false }
    return await updateOutput(.route) { routing, actual in
      actual.device != target.id && routing.setDefault(target.id)
    } available: { routing in
      routing.routes().outputs.contains(target)
    } confirmed: { actual in
      actual.device == target.id && actual.uid == target.uid
    }
  }

  func setMuted(_ muted: Bool, for id: AudioObjectID, uid: String) async -> Bool {
    guard device == id, outputUID == uid, canMute, self.muted != muted else { return false }
    return await updateOutput(.mute) { routing, actual in
      actual.canMute && actual.muted == !muted && routing.setMuted(muted, on: id)
    } confirmed: { actual in
      actual.device == id && actual.uid == uid && actual.muted == muted
    }
  }

  private func updateOutput(
    _ kind: AudioChange,
    write: @escaping @Sendable (any AudioRouting, AudioSnapshot) -> Bool,
    available: @escaping @Sendable (any AudioRouting) -> Bool = { _ in true },
    confirmed: @escaping @Sendable (AudioSnapshot) -> Bool
  ) async -> Bool {
    guard !Task.isCancelled, !changingAudio else { return false }
    change = kind
    request += 1
    let result: AudioSnapshot = await withCheckedContinuation { reply in
      hardwareQueue.async { [routing, audio] in
        // IDs can be reused after a disconnect. Validate both the row and the source route.
        let valid = available(routing)
        var actual = routing.current()
        if valid, actual.device == audio.device, actual.uid == audio.uid, write(routing, actual) {
          // HAL may acknowledge the write before publishing the new state.
          for attempt in 0..<5 {
            if attempt > 0 { Thread.sleep(forTimeInterval: 0.08) }
            actual = routing.current()
            if confirmed(actual) { break }
          }
        } else if valid {
          actual = routing.current()
        }
        reply.resume(returning: actual)
      }
    }
    // Discard polls started before or during the change, including old volume callbacks.
    request += 1
    routeRevision = request
    audio = result
    change = nil
    return confirmed(result)
  }

  func setVolume(_ percent: Int, for original: AudioObjectID, uid: String) {
    guard !changingAudio, original == device, uid == outputUID, adjustable else { return }
    let level = min(100, max(0, percent))
    if let writeVolume {
      request += 1
      writeVolume(level)
      return
    }
    let device = original
    request += 1
    let revision = request
    hardwareQueue.async {
      Audio.setVolume(level, on: device, uid: uid)
      let confirmed = Audio.volume(device)
      Task { @MainActor in
        guard self.request == revision, self.device == device, self.outputUID == uid else { return }
        self.audio.volume = confirmed
      }
    }
  }

  func start() {
    guard !started else { return }
    started = true
    let reader = Reader()
    Task { [weak self] in
      while !Task.isCancelled, self != nil {
        let next = ContinuousClock.now + .seconds(1)
        let sample = await reader.read(interface: self?.wifiInterface)
        self?.traffic.record(sample.counters)
        self?.record(
          cpu: sample.cpu, gpu: sample.gpu, ram: sample.ram,
          pressure: sample.pressure, at: sample.time)
        try? await Task.sleep(until: next, clock: .continuous)
      }
    }
    Task { [weak self] in
      while !Task.isCancelled, self != nil {
        let revision = self?.request
        let info = await Task.detached(priority: .utility) { Details() }.value
        self?.battery = info.battery
        self?.isCharging = info.isCharging
        self?.power = info.power
        self?.wifi = info.wifi
        self?.wifiInterface = info.wifiInterface
        self?.ip = info.ip
        if let revision { self?.recordAudio(info.audio, revision: revision) }
        try? await Task.sleep(for: .seconds(3))
      }
    }
  }

  func record(cpu: Int?, gpu: Int?, ram: Int?, pressure: Bool, at time: TimeInterval) {
    self.cpu = cpu
    self.gpu = gpu
    self.ram = ram
    let lastSample = historyTimes.last ?? nil
    let gap = lastSample.map { time - $0 > 2.5 } ?? false
    let keep = 40 - (gap ? 2 : 1)
    historyTimes = Array(historyTimes.suffix(keep)) + (gap ? [nil, time] : [time])
    history = Array(history.suffix(keep)) + (gap ? [nil, cpu] : [cpu])
    severity = monitor.update(cpu: cpu, gpu: gpu, pressure: pressure, at: time)
  }
}

private actor Reader {
  private typealias Ticks = (UInt32, UInt32, UInt32, UInt32)
  private var previous: Ticks?

  func read(interface: String?) -> (
    cpu: Int?, gpu: Int?, ram: Int?, pressure: Bool, time: TimeInterval, counters: Traffic.Counters?
  ) {
    let host = mach_host_self()
    defer { mach_port_deallocate(mach_task_self_, host) }
    var pressure: Int32 = 0
    var size = MemoryLayout.size(ofValue: pressure)
    let critical =
      sysctlbyname("kern.memorystatus_vm_pressure_level", &pressure, &size, nil, 0) == 0
      && pressure == 4
    // Darwin’s monotonic clock includes sleep, unlike systemUptime.
    let time = Double(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)) / 1e9
    return (cpu(host), gpu(), ram(host), critical, time, interface.flatMap(Traffic.Counters.read))
  }

  private func cpu(_ host: host_t) -> Int? {
    var load = host_cpu_load_info_data_t()
    var count = mach_msg_type_number_t(
      MemoryLayout.size(ofValue: load) / MemoryLayout<integer_t>.stride)
    let result = withUnsafeMutablePointer(to: &load) { ptr in
      ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
        host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
      }
    }
    guard result == KERN_SUCCESS else {
      previous = nil
      return nil
    }
    let t = load.cpu_ticks
    defer { previous = t }
    guard let old = previous else { return nil }
    let busy = Int(t.0 &- old.0) + Int(t.1 &- old.1) + Int(t.3 &- old.3)
    let total = busy + Int(t.2 &- old.2)
    return total > 0 ? busy * 100 / total : nil
  }

  private func ram(_ host: host_t) -> Int? {
    var stats = vm_statistics64_data_t()
    var count = mach_msg_type_number_t(
      MemoryLayout.size(ofValue: stats) / MemoryLayout<integer_t>.stride)
    let result = withUnsafeMutablePointer(to: &stats) { ptr in
      ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
        host_statistics64(host, HOST_VM_INFO64, $0, &count)
      }
    }
    guard result == KERN_SUCCESS else { return nil }
    // App memory (excluding purgeable pages), wired and compressed memory.
    let pages =
      max(0, Int(stats.internal_page_count) - Int(stats.purgeable_count))
      + Int(stats.wire_count) + Int(stats.compressor_page_count)
    let total = Int(ProcessInfo.processInfo.physicalMemory)
    return total > 0 ? min(100, pages * Int(getpagesize()) * 100 / total) : nil
  }

  private func gpu() -> Int? {
    var iterator: io_iterator_t = 0
    guard
      IOServiceGetMatchingServices(
        kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &iterator) == KERN_SUCCESS
    else { return nil }
    defer { IOObjectRelease(iterator) }
    var peak: Int?
    while true {
      let service = IOIteratorNext(iterator)
      guard service != 0 else { return peak }
      defer { IOObjectRelease(service) }
      guard
        let stats = IORegistryEntryCreateCFProperty(
          service, "PerformanceStatistics" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
          as? [String: Any],
        let value = (stats["Device Utilization %"] as? NSNumber)?.doubleValue,
        (0...100).contains(value)
      else { continue }
      peak = max(peak ?? 0, Int(value))
    }
  }
}

private struct Details: Sendable {
  var battery: Int?
  var isCharging = false
  var power: String?
  var wifi: Bool?
  var wifiInterface: String?
  var ip: String?
  var audio = AudioSnapshot()

  init() {
    readBattery()
    if let interface = CWWiFiClient.shared().interface() {
      wifi = interface.powerOn()
      wifiInterface = wifi == true ? interface.interfaceName : nil
      if let name = wifiInterface,
        let store = SCDynamicStoreCreate(nil, "orbita" as CFString, nil, nil),
        let state = SCDynamicStoreCopyValue(
          store, "State:/Network/Interface/\(name)/IPv4" as CFString) as? [String: Any]
      {
        ip = (state["Addresses"] as? [String])?.first
      }
    }
    audio = Audio().current()
  }

  private mutating func readBattery() {
    guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
      let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
    else { return }
    for source in list {
      guard
        let data = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue()
          as? [String: Any],
        data[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
        data[kIOPSIsPresentKey] as? Bool != false
      else { continue }
      if let current = data[kIOPSCurrentCapacityKey] as? Int,
        let capacity = data[kIOPSMaxCapacityKey] as? Int, capacity > 0,
        (0...capacity).contains(current)
      {
        battery = current * 100 / capacity
      }
      isCharging = data[kIOPSIsChargingKey] as? Bool == true
      let draining = data[kIOPSPowerSourceStateKey] as? String == kIOPSBatteryPowerValue
      if isCharging {
        power = tr("Charging", "Carregando")
      } else if draining {
        power = tr("On battery", "Usando bateria")
      } else if data[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue {
        power = battery == 100 ? tr("Charged", "Carregada") : tr("Plugged in", "Na tomada")
      }
      if isCharging || draining,
        let minutes = data[isCharging ? kIOPSTimeToFullChargeKey : kIOPSTimeToEmptyKey] as? Int,
        minutes > 0
      {
        power?.append(String(format: " · %d:%02d", locale: appLocale, minutes / 60, minutes % 60))
      }
      return
    }
  }
}

private struct Audio: AudioRouting {
  func current() -> AudioSnapshot {
    guard let device = Self.defaultOutput() else { return AudioSnapshot() }
    let mute = Self.address(kAudioDevicePropertyMute)
    let flag: UInt32? = Self.read(device, mute, initial: 0)
    let transport = Self.address(
      kAudioDevicePropertyTransportType, scope: kAudioObjectPropertyScopeGlobal)
    return AudioSnapshot(
      device: device, output: Self.name(device), adjustable: Self.adjustable(device),
      volume: Self.volume(device), muted: flag.map { $0 != 0 },
      uid: Self.name(device, selector: kAudioDevicePropertyDeviceUID),
      canMute: flag != nil && Self.writable(device, mute),
      transport: Self.read(device, transport, initial: 0))
  }

  func routes() -> AudioRoutes {
    let system = AudioObjectID(kAudioObjectSystemObject)
    let global = kAudioObjectPropertyScopeGlobal
    let input = Self.address(kAudioHardwarePropertyDefaultInputDevice, scope: global)
    var result = AudioRoutes()
    if let id = Self.read(system, input, initial: AudioObjectID(0)), id != 0 {
      result.input = Self.name(id)
    }
    var property = Self.address(kAudioHardwarePropertyDevices, scope: global)
    var size: UInt32 = 0
    let stride = UInt32(MemoryLayout<AudioObjectID>.stride)
    guard AudioObjectGetPropertyDataSize(system, &property, 0, nil, &size) == noErr,
      size > 0, size % stride == 0, size / stride <= 256
    else { return result }
    var ids = [AudioObjectID](repeating: 0, count: Int(size / stride))
    guard AudioObjectGetPropertyData(system, &property, 0, nil, &size, &ids) == noErr else {
      return result
    }
    let alive = Self.address(kAudioDevicePropertyDeviceIsAlive, scope: global)
    let eligible = Self.address(kAudioDevicePropertyDeviceCanBeDefaultDevice)
    for id in ids.prefix(Int(size / stride)) where id != 0 {
      guard Self.read(id, alive, initial: UInt32(0)) == 1,
        Self.read(id, eligible, initial: UInt32(0)) == 1,
        let name = Self.name(id), !name.isEmpty,
        let uid = Self.name(id, selector: kAudioDevicePropertyDeviceUID), !uid.isEmpty
      else { continue }
      result.outputs.append(AudioOutput(id: id, uid: uid, name: name))
    }
    return result
  }

  func setDefault(_ id: AudioObjectID) -> Bool {
    var property = Self.address(
      kAudioHardwarePropertyDefaultOutputDevice, scope: kAudioObjectPropertyScopeGlobal)
    var target = id
    return AudioObjectSetPropertyData(
      AudioObjectID(kAudioObjectSystemObject), &property, 0, nil,
      UInt32(MemoryLayout.size(ofValue: target)), &target) == noErr
  }

  func setMuted(_ muted: Bool, on id: AudioObjectID) -> Bool {
    var property = Self.address(kAudioDevicePropertyMute)
    var flag: UInt32 = muted ? 1 : 0
    return AudioObjectSetPropertyData(
      id, &property, 0, nil, UInt32(MemoryLayout.size(ofValue: flag)), &flag) == noErr
  }

  static func address(
    _ selector: AudioObjectPropertySelector,
    scope: AudioObjectPropertyScope = kAudioDevicePropertyScopeOutput
  ) -> AudioObjectPropertyAddress {
    AudioObjectPropertyAddress(
      mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
  }

  static var volumeAddress: AudioObjectPropertyAddress {
    address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
  }

  static func read<T: BitwiseCopyable>(
    _ device: AudioObjectID, _ property: AudioObjectPropertyAddress, initial: T
  ) -> T? {
    var property = property
    var value = initial
    var size = UInt32(MemoryLayout<T>.size)
    guard AudioObjectGetPropertyData(device, &property, 0, nil, &size, &value) == noErr,
      size == MemoryLayout<T>.size
    else { return nil }
    return value
  }

  static func defaultOutput() -> AudioObjectID? {
    let property = address(
      kAudioHardwarePropertyDefaultOutputDevice, scope: kAudioObjectPropertyScopeGlobal)
    guard
      let id = read(AudioObjectID(kAudioObjectSystemObject), property, initial: AudioObjectID(0)),
      id != 0
    else { return nil }
    return id
  }

  static func name(
    _ device: AudioObjectID, selector: AudioObjectPropertySelector = kAudioObjectPropertyName
  ) -> String? {
    var property = address(selector, scope: kAudioObjectPropertyScopeGlobal)
    var value: Unmanaged<CFString>?
    var size = UInt32(MemoryLayout.size(ofValue: value))
    guard AudioObjectGetPropertyData(device, &property, 0, nil, &size, &value) == noErr,
      let value
    else { return nil }
    return value.takeRetainedValue() as String
  }

  static func volume(_ device: AudioObjectID) -> Int? {
    guard let scalar: Float32 = read(device, volumeAddress, initial: 0), (0...1).contains(scalar)
    else { return nil }
    return Int((scalar * 100).rounded())
  }

  static func adjustable(_ device: AudioObjectID) -> Bool {
    writable(device, volumeAddress)
  }

  static func writable(_ device: AudioObjectID, _ address: AudioObjectPropertyAddress) -> Bool {
    var property = address
    var writable = DarwinBoolean(false)
    return AudioObjectIsPropertySettable(device, &property, &writable) == noErr
      && writable.boolValue
  }

  static func setVolume(_ percent: Int, on device: AudioObjectID, uid: String) {
    guard !uid.isEmpty, defaultOutput() == device, adjustable(device),
      name(device, selector: kAudioDevicePropertyDeviceUID) == uid
    else { return }
    var property = volumeAddress
    var scalar = Float32(percent) / 100
    _ = AudioObjectSetPropertyData(
      device, &property, 0, nil, UInt32(MemoryLayout<Float32>.size), &scalar)
  }
}
