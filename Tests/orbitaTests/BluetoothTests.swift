import Dispatch
import Synchronization
import Testing

@testable import orbita

private func headset(connected: Bool) -> BluetoothDevice {
  BluetoothDevice(
    id: "00:11:22:33:44:55", name: "Headphones", connected: connected,
    symbol: "headphones", batteries: [])
}

@Test @MainActor func bluetoothUsesConfirmedStateAndRejectsStaleClicks() async {
  let writes = Mutex([Bool]())
  let bluetooth = Bluetooth(
    read: {
      let connected = writes.withLock { $0.last ?? false }
      return BluetoothSnapshot(powered: true, devices: [headset(connected: connected)])
    },
    control: { device in
      writes.withLock { $0.append(!device.connected) }
      return .requested
    })
  let idle = headset(connected: false)
  let active = headset(connected: true)
  await bluetooth.toggle(idle)  // No reading yet.
  #expect(bluetooth.loading && writes.withLock { $0.isEmpty })
  await bluetooth.refresh()
  await bluetooth.toggle(idle)
  #expect(bluetooth.snapshot?.devices == [active])
  #expect(bluetooth.pending == nil && bluetooth.failed == nil)
  await bluetooth.toggle(idle)  // The old Connect button must not disconnect it.
  await bluetooth.toggle(active)
  #expect(bluetooth.snapshot?.devices == [idle])
  #expect(writes.withLock { $0 } == [true, false])
}

@Test @MainActor func bluetoothNeverGuessesConnectionState() async {
  let active = headset(connected: true)
  let reading = Mutex<BluetoothSnapshot?>(BluetoothSnapshot(powered: true, devices: [active]))
  let bluetooth = Bluetooth(
    read: { reading.withLock { $0 } },
    control: { _ in
      reading.withLock { $0 = nil }
      return .requested
    })
  await bluetooth.refresh()
  await bluetooth.toggle(active)
  #expect(bluetooth.failed == active && bluetooth.pending == nil)
  #expect(bluetooth.snapshot == nil && !bluetooth.loading)
}

@Test @MainActor func bluetoothDenialAndReadOnlyFallback() async {
  let idle = headset(connected: false)
  let snapshot = BluetoothSnapshot(powered: true, devices: [idle])
  let bluetooth = Bluetooth(read: { snapshot }, control: { _ in .denied })
  await bluetooth.refresh()
  await bluetooth.toggle(idle)
  #expect(bluetooth.denied && bluetooth.failed == idle)
  #expect(bluetooth.snapshot == snapshot)
  let bare = Bluetooth(read: { snapshot }, control: nil)
  await bare.refresh()
  await bare.toggle(idle)
  #expect(!bare.canControl && bare.snapshot == snapshot && bare.failed == nil)
}

@Test @MainActor func bluetoothIgnoresAnOlderPollAfterConnecting() async throws {
  let reads = Mutex(0)
  let finish = DispatchSemaphore(value: 0)
  let bluetooth = Bluetooth(
    read: {
      let count = reads.withLock {
        $0 += 1
        return $0
      }
      if count == 2 { #expect(finish.wait(timeout: .now() + 2) == .success) }
      return BluetoothSnapshot(powered: true, devices: [headset(connected: count > 2)])
    }, control: { _ in .requested })
  await bluetooth.refresh()
  let poll = Task { await bluetooth.refresh() }
  let deadline = ContinuousClock.now + .seconds(1)
  while reads.withLock({ $0 }) < 2 && ContinuousClock.now < deadline { await Task.yield() }
  try #require(reads.withLock { $0 } == 2)
  await bluetooth.toggle(headset(connected: false))
  finish.signal()
  await poll.value
  #expect(bluetooth.snapshot?.devices == [headset(connected: true)])
}
