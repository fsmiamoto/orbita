import Foundation

enum AppLanguage: String, Sendable {
  case english = "en-US"
  case portuguese = "pt-BR"

  init(_ setting: String?) {
    let tag = setting?.trimmingCharacters(in: .whitespacesAndNewlines)
      .replacingOccurrences(of: "_", with: "-").lowercased()
    self = tag == "pt-br" ? .portuguese : .english
  }
}

private let language = AppLanguage(ProcessInfo.processInfo.environment["ORBITA_LANGUAGE"])
let appLocale = Locale(identifier: language.rawValue)

func tr(_ english: String, _ portuguese: String) -> String {
  language == .portuguese ? portuguese : english
}

func oneDecimal(_ value: Double) -> String {
  value.formatted(.number.locale(appLocale).grouping(.never).precision(.fractionLength(1)))
}
