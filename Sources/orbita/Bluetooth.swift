import Combine
import CoreBluetooth
import Foundation
import IOBluetooth

@MainActor final class Bluetooth: ObservableObject {
  enum Result { case requested, denied, failed }
  typealias Control = @Sendable (BluetoothDevice) -> Result

  @Published private(set) var snapshot: BluetoothSnapshot?
  @Published private(set) var loading = true
  @Published private(set) var pending: BluetoothDevice?
  @Published private(set) var failed: BluetoothDevice?
  @Published private(set) var denied = false
  private let read: @Sendable () -> BluetoothSnapshot?
  private let control: Control?
  private var reading = false
  private var revision = 0
  var canControl: Bool { control != nil }

  init(
    read: @escaping @Sendable () -> BluetoothSnapshot? = {
      command(
        "/usr/sbin/system_profiler", ["SPBluetoothDataType", "-json", "-timeout", "4"], timeout: 5
      )
      .flatMap(BluetoothSnapshot.parse)
    },
    control: Control? = Bluetooth.nativeControl
  ) {
    self.read = read
    self.control = control
  }

  // Never touch IOBluetooth on hover, or from a bare executable without a usage description.
  private static var nativeControl: Control? {
    guard Bundle.main.object(forInfoDictionaryKey: "NSBluetoothAlwaysUsageDescription") != nil
    else {
      return nil
    }
    return { target in
      func denied() -> Bool {
        CBManager.authorization == .denied || CBManager.authorization == .restricted
      }
      guard !denied() else { return .denied }
      guard let device = IOBluetoothDevice(addressString: target.id), device.isPaired() else {
        return denied() ? .denied : .failed
      }
      guard device.isConnected() == target.connected else { return .requested }
      let status = target.connected ? device.closeConnection() : device.openConnection()
      if denied() { return .denied }
      return status == kIOReturnSuccess ? .requested : .failed
    }
  }

  func refresh() async {
    guard !reading, pending == nil else { return }
    reading = true
    let start = revision
    let next = await Task.detached(priority: .utility, operation: read).value
    reading = false
    // A poll started before the click must not replace the confirmed result.
    guard start == revision else { return }
    snapshot = next
    loading = false
    if let failed, connection(of: failed) != failed.connected {
      self.failed = nil
      denied = false
    }
  }

  func toggle(_ device: BluetoothDevice) async {
    guard let control, pending == nil, connection(of: device) == device.connected else { return }
    revision += 1
    pending = device
    failed = nil
    denied = false
    defer { pending = nil }
    let result = await Task.detached { control(device) }.value
    // A successful request can precede the system's connection state by a few beats.
    for attempt in 0...3 {
      if attempt > 0 { try? await Task.sleep(for: .milliseconds(400)) }
      snapshot = await Task.detached(priority: .utility, operation: read).value
      if connection(of: device) == !device.connected { return }
      if result != .requested || snapshot?.powered != true { break }
    }
    denied = result == .denied
    failed = device
  }

  private func connection(of device: BluetoothDevice) -> Bool? {
    guard let snapshot, snapshot.powered else { return nil }
    return snapshot.devices.first { $0.id == device.id }?.connected
  }
}
