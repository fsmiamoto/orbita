import AppKit
import Testing

@testable import orbita

struct BluetoothSnapshotTests {
  private func report(_ state: String, connected: String = "", disconnected: String = "") -> String
  {
    """
    {"SPBluetoothDataType": [{
      "controller_properties": {"controller_state": "\(state)"},
      "device_connected": [\(connected)],
      "device_not_connected": [\(disconnected)]
    }]}
    """
  }

  @Test func requiresKnownControllerState() {
    for json in [
      "invalid", "{}", #"{"SPBluetoothDataType": []}"#,
      #"{"SPBluetoothDataType": [{"controller_properties": {"controller_state": true}}]}"#,
      report("unknown"),
    ] {
      #expect(BluetoothSnapshot.parse(json) == nil)
    }
    let stale = #"{"Keyboard": {"device_address": "AA:BB:CC:DD:EE:FF"}}"#
    #expect(
      BluetoothSnapshot.parse(report("attrib_off", connected: stale, disconnected: stale))
        == BluetoothSnapshot(powered: false, devices: []))
    #expect(
      BluetoothSnapshot.parse(report("attrib_on")) == BluetoothSnapshot(powered: true, devices: []))
  }

  @Test func sortsByConnectionNameAndAddressAndPrefersConnectedDuplicates() throws {
    let json = report(
      "attrib_on",
      connected: """
        {"Studio": {"device_address": "AA-BB-CC-DD-EE-02", "device_minorType": "Headset"}},
        {"alpha": {"device_address": "aa:bb:cc:dd:ee:03", "device_minorType": "Mouse"}},
        {"Studio": {"device_address": "aa:bb:cc:dd:ee:01", "device_minorType": "Keyboard"}}
        """,
      disconnected: """
        {"A duplicate": {"device_address": "aa:bb:cc:dd:ee:02"}},
        {"Speaker": {"device_address": "aa:bb:cc:dd:ee:04"}},
        {"Accessory": {"device_address": "aa:bb:cc:dd:ee:05"}}
        """)
    let devices = try #require(BluetoothSnapshot.parse(json)?.devices)
    #expect(devices.map(\.name) == ["alpha", "Studio", "Studio", "Accessory", "Speaker"])
    #expect(devices.map(\.connected) == [true, true, true, false, false])
    #expect(devices.map(\.id).contains("aa:bb:cc:dd:ee:02"))
    #expect(
      devices.map(\.symbol) == [
        "computermouse", "keyboard", "headphones", "dot.radiowaves.left.and.right", "hifispeaker",
      ])
    for device in devices {
      #expect(NSImage(systemSymbolName: device.symbol, accessibilityDescription: nil) != nil)
    }
  }

  @Test func parsesAirPodsAndGeneralBatteryLevelsIncludingZero() {
    let json = report(
      "attrib_on",
      connected: """
        {"AirPods Pro": {
          "device_address": "AA-BB-CC-DD-EE-FF", "device_minorType": "Headphones",
          "device_batteryLevelCase": "100%", "device_batteryLevelLeft": "0%",
          "device_batteryLevelRight": "85 %", "device_batteryLevelMain": "42%"
        }},
        {"Magic Mouse": {"device_address": "11:22:33:44:55:66", "device_batteryLevelMain": 0}}
        """)
    let expected = BluetoothSnapshot(
      powered: true,
      devices: [
        BluetoothDevice(
          id: "aa:bb:cc:dd:ee:ff", name: "AirPods Pro", connected: true, symbol: "airpodspro",
          batteries: [
            .init(part: .left, level: 0), .init(part: .right, level: 85),
            .init(part: .caseUnit, level: 100),
          ]),
        BluetoothDevice(
          id: "11:22:33:44:55:66", name: "Magic Mouse", connected: true, symbol: "computermouse",
          batteries: [.init(part: .device, level: 0)]),
      ])
    #expect(BluetoothSnapshot.parse(json) == expected)
  }

  @Test func spotlightPrioritizesLowestKnownChargeAmongConnectedDevices() {
    let json = report(
      "attrib_on",
      connected: """
        {"A": {"device_address": "aa:bb:cc:dd:ee:01"}},
        {"B": {"device_address": "aa:bb:cc:dd:ee:02", "device_batteryLevelMain": "80%"}},
        {"C": {"device_address": "aa:bb:cc:dd:ee:03", "device_batteryLevelCase": "15%"}}
        """,
      disconnected: #"{"D": {"device_address": "aa:bb:cc:dd:ee:04", "device_batteryLevelMain": 1}}"#
    )
    #expect(BluetoothSnapshot.parse(json)?.spotlight?.name == "C")
  }

  @Test func skipsMalformedDevicesAndDropsOnlyInvalidLevels() throws {
    let json = report(
      "attrib_on",
      connected: """
        null, {"Missing": {}}, {"  ": {"device_address": "aa:bb:cc:dd:ee:01"}},
        {"Short": {"device_address": "aa:bb:cc:dd:ee"}},
        {"Invalid": {"device_address": "aa:bb:cc:dd:ee:gg"}},
        {"Mixed": {"device_address": "aa-bb:cc:dd:ee:02"}},
        {"AirPods": {"device_address": "aa:bb:cc:dd:ee:03", "device_batteryLevelLeft": "72%",
          "device_batteryLevelRight": "101%", "device_batteryLevelCase": "-5%"}},
        {"Keyboard": {"device_address": "aa:bb:cc:dd:ee:04", "device_batteryLevelMain": true}},
        {"Mouse": {"device_address": "aa:bb:cc:dd:ee:05", "device_batteryLevelMain": "3.5%"}}
        """)
    let devices = try #require(BluetoothSnapshot.parse(json)?.devices)
    #expect(devices.map(\.name) == ["AirPods", "Keyboard", "Mouse"])
    #expect(devices.map(\.batteries) == [[.init(part: .left, level: 72)], [], []])
  }
}
