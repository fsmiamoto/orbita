import Darwin
import Foundation

enum BarAppearance: String, Sendable {
  case auto, dark, light
}

struct ColorOverrides: Sendable {
  var background: UInt32?
  var foreground: UInt32?
  var accent: UInt32?

  fileprivate mutating func set(_ key: String, to value: String) {
    guard let hex = value.wholeMatch(of: #/#([0-9a-fA-F]{6})/#),
      let rgb = UInt32(hex.1, radix: 16)
    else { return }
    switch key {
    case "background": background = rgb
    case "foreground": foreground = rgb
    case "accent": accent = rgb
    default: break
    }
  }
}

struct OrbitaConfig {
  static let current = OrbitaConfig(
    directory: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
      ".config/orbita"),
    environment: ProcessInfo.processInfo.environment)

  private(set) var language: String?
  private(set) var reduceMotion = false
  private var configuredAutoHide: Bool?
  private(set) var devinEnabled = true
  private(set) var bluetoothEnabled = true
  private(set) var appearance: BarAppearance?
  private(set) var colors = ColorOverrides()
  private(set) var lightColors = ColorOverrides()
  private(set) var darkColors = ColorOverrides()
  private(set) var svgs: [String: String] = [:]
  private(set) var symbols: [String: String] = [:]

  func autoHide(arguments: [String]) -> Bool {
    configuredAutoHide ?? arguments.contains("--auto-hide")
  }

  init(directory: URL, environment: [String: String] = [:]) {
    // Stow may link config.toml itself. Resolve artwork against the config directory.
    let file = directory.appendingPathComponent("config.toml").resolvingSymlinksInPath()
    if let data = LocalFile.read(file.path), let text = String(data: data, encoding: .utf8) {
      parse(text, directory: directory)
    }
    if let value = environment["ORBITA_LANGUAGE"] { language = value }
    if let value = environment["ORBITA_REDUCE_MOTION"] { reduceMotion = value == "1" }
    if let json = environment["ORBITA_SVGS"] { svgs = Self.mapping(json) }
    if let json = environment["ORBITA_SYMBOLS"] { symbols = Self.mapping(json) }
  }

  static func mapping(_ json: String) -> [String: String] {
    guard json.utf8.count <= 32_768,
      let entries = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any],
      entries.count <= 64
    else { return [:] }
    return entries.compactMapValues { $0 as? String }
  }

  // Small TOML subset: named tables, single-line quoted strings and booleans.
  private mutating func parse(_ text: String, directory: URL) {
    var section = ""
    for line in text.split(whereSeparator: \.isNewline) {
      let row = line.trimmingCharacters(in: .whitespaces)
      if row.hasPrefix("[") {
        let table = row.wholeMatch(
          of: #/\[\s*(colors(?:\s*\.\s*(?:light|dark))?|svgs|symbols|widgets)\s*\]\s*(?:#.*)?/#)
        section = table.map { $0.1.filter { !$0.isWhitespace } } ?? "unknown"
        continue
      }
      guard
        let pair = row.wholeMatch(
          of:
            #/([A-Za-z0-9_-]+|"(?:[^"\\]|\\.)*"|'[^']*')\s*=\s*(true|false|"(?:[^"\\]|\\.)*"|'[^']*')\s*(?:#.*)?/#
        ),
        let key = Self.key(pair.1), !key.isEmpty
      else { continue }
      if let value = Bool(String(pair.2)) {
        switch (section, key) {
        case ("", "reduce_motion"): reduceMotion = value
        case ("", "auto_hide"): configuredAutoHide = value
        case ("widgets", "devin"): devinEnabled = value
        case ("widgets", "bluetooth"): bluetoothEnabled = value
        default: break
        }
        continue
      }
      guard let value = Self.string(pair.2), !value.isEmpty else { continue }
      switch section {
      case "" where key == "language": language = value
      case "colors" where key == "appearance":
        if let mode = BarAppearance(rawValue: value) { appearance = mode }
      case "colors": colors.set(key, to: value)
      case "colors.light": lightColors.set(key, to: value)
      case "colors.dark": darkColors.set(key, to: value)
      case "symbols": symbols[key] = value
      case "svgs":
        guard !value.hasPrefix("~"), !value.hasPrefix("//"), !value.contains("://"),
          !value.utf8.contains(0)
        else { continue }
        let path = value.hasPrefix("/") ? value : directory.appendingPathComponent(value).path
        // Follow Stow links without normalizing invalid paths into readable files.
        var info = stat()
        if lstat(path, &info) == 0, info.st_mode & S_IFMT == S_IFLNK {
          guard let target = realpath(path, nil) else { continue }
          defer { free(target) }
          svgs[key] = String(validatingCString: target)
        } else {
          svgs[key] = path
        }
      default: continue
      }
    }
  }

  private static func key(_ token: Substring) -> String? {
    token.first == "\"" || token.first == "'" ? string(token) : String(token)
  }

  private static func string(_ token: Substring) -> String? {
    if token.first == "'" { return String(token.dropFirst().dropLast()) }
    return try? JSONDecoder().decode(String.self, from: Data(token.utf8))
  }
}

enum LocalFile {
  static func read(_ path: String) -> Data? {
    let limit = 65_536
    var info = stat()
    var volume = statfs()
    guard path.hasPrefix("/"), !path.hasPrefix("//"), !path.utf8.contains(0),
      lstat(path, &info) == 0, info.st_mode & S_IFMT == S_IFREG,
      info.st_size > 0, info.st_size <= limit, statfs(path, &volume) == 0,
      volume.f_flags & UInt32(MNT_LOCAL) != 0
    else { return nil }
    let fd = open(path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK | O_NOCTTY)
    guard fd >= 0 else { return nil }
    defer { close(fd) }
    // Recheck identity after opening, and bound the read even if the file grows.
    var opened = stat()
    guard fstat(fd, &opened) == 0, opened.st_dev == info.st_dev, opened.st_ino == info.st_ino,
      opened.st_mode & S_IFMT == S_IFREG, opened.st_size == info.st_size,
      fstatfs(fd, &volume) == 0, volume.f_flags & UInt32(MNT_LOCAL) != 0
    else { return nil }
    var bytes = [UInt8](repeating: 0, count: Int(info.st_size) + 1)
    guard Darwin.read(fd, &bytes, bytes.count) == info.st_size else { return nil }
    return Data(bytes.dropLast())
  }
}
