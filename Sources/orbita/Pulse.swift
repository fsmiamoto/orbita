import Foundation

enum Pulse {
  static func columns(_ history: [Int?]) -> [Int?] {
    let recent = history.suffix(7)
    let padding = [Int?](repeating: nil, count: 7 - recent.count)
    return padding
      + recent.map { sample in
        sample.map { (min(100, max(0, $0)) + 19) / 20 }
      }
  }

  static func value(cpu: Int?, severity: Severity) -> String {
    let reading = cpu.map { "CPU \($0)%" } ?? tr("CPU unavailable", "CPU indisponível")
    switch severity {
    case .normal: return reading
    case .warning: return reading + tr(", warning", ", alerta")
    case .critical: return reading + tr(", critical", ", crítico")
    }
  }

  static func age(_ times: [TimeInterval?], at index: Int) -> Int? {
    guard times.indices.contains(index), let time = times[index],
      let latest = times.reversed().lazy.compactMap({ $0 }).first
    else { return nil }
    return Int(exactly: (latest - time).rounded())
  }
}
