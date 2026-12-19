import Foundation

struct BluetoothSnapshot: Equatable, Sendable {
  let powered: Bool
  let devices: [BluetoothDevice]

  // Show the accessory closest to running out, without reordering the pinned list.
  var spotlight: BluetoothDevice? {
    devices.filter(\.connected).min { $0.lowestCharge < $1.lowestCharge }
  }

  static func parse(_ json: String) -> BluetoothSnapshot? {
    guard let root = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any],
      let report = (root["SPBluetoothDataType"] as? [[String: Any]])?.first,
      let controller = report["controller_properties"] as? [String: Any],
      let state = controller["controller_state"] as? String
    else { return nil }
    if state == "attrib_off" { return Self(powered: false, devices: []) }
    guard state == "attrib_on" else { return nil }

    var devices: [BluetoothDevice] = []
    for (key, connected) in [("device_connected", true), ("device_not_connected", false)] {
      for case let row as [String: Any] in report[key] as? [Any] ?? [] {
        for (name, value) in row {
          guard let info = value as? [String: Any],
            let device = BluetoothDevice(name: name, info: info, connected: connected)
          else { continue }
          devices.append(device)
        }
      }
    }
    devices.sort {
      if $0.connected != $1.connected { return $0.connected }
      return ($0.name.lowercased(), $0.id, $0.name) < ($1.name.lowercased(), $1.id, $1.name)
    }
    var seen: Set<String> = []
    return Self(powered: true, devices: devices.filter { seen.insert($0.id).inserted })
  }
}

struct BluetoothDevice: Equatable, Sendable, Identifiable {
  let id: String
  let name: String
  let connected: Bool
  let symbol: String
  let batteries: [Battery]

  fileprivate var lowestCharge: Int { batteries.map(\.level).min() ?? .max }

  struct Battery: Equatable, Sendable {
    enum Part: Sendable { case device, left, right, caseUnit }
    let part: Part
    let level: Int
  }
}

extension BluetoothDevice {
  fileprivate init?(name: String, info: [String: Any], connected: Bool) {
    let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !name.isEmpty, let address = info["device_address"] as? String,
      !address.contains(":") || !address.contains("-")
    else { return nil }
    let id = address.lowercased().replacingOccurrences(of: "-", with: ":")
    guard id.wholeMatch(of: /[0-9a-f]{2}(:[0-9a-f]{2}){5}/) != nil else { return nil }

    self.id = id
    self.name = name
    self.connected = connected
    symbol = Self.symbol(name: name, type: info["device_minorType"] as? String ?? "")
    let left = Self.level(info["device_batteryLevelLeft"])
    let right = Self.level(info["device_batteryLevelRight"])
    let main =
      Self.level(info["device_batteryLevelMain"]) ?? Self.level(info["device_batteryLevel"])
    let levels: [(Battery.Part, Int?)] = [
      (.device, left == nil && right == nil ? main : nil),
      (.left, left), (.right, right),
      (.caseUnit, Self.level(info["device_batteryLevelCase"])),
    ]
    batteries = levels.compactMap { part, level in
      level.map { Battery(part: part, level: $0) }
    }
  }

  private static func level(_ value: Any?) -> Int? {
    if let number = value as? NSNumber {
      guard CFGetTypeID(number) != CFBooleanGetTypeID(), let level = number as? Int,
        (0...100).contains(level)
      else { return nil }
      return level
    }
    guard let text = value as? String, let match = text.wholeMatch(of: /\s*([0-9]{1,3})\s*%?\s*/),
      let level = Int(match.1), level <= 100
    else { return nil }
    return level
  }

  private static func symbol(name: String, type: String) -> String {
    let label = "\(type) \(name)".lowercased()
    if label.contains("airpods max") { return "airpods.max" }
    if label.contains("airpods pro") { return "airpodspro" }
    if label.contains("airpods") { return "airpods" }
    if label.contains("mouse") { return "computermouse" }
    if label.contains("keyboard") { return "keyboard" }
    if label.contains("speaker") { return "hifispeaker" }
    if label.contains("headphone") || label.contains("headset") || label.contains("earbud") {
      return "headphones"
    }
    return "dot.radiowaves.left.and.right"
  }
}
