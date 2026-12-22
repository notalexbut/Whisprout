import Foundation

// macOS resolves the system language (or its per-app override) for this bundle.
// Speech recognition and user content are independent of this choice.
enum InterfaceLanguage: String {
    case english = "en", simplified = "zh-Hans", traditional = "zh-Hant"
    static let current = InterfaceLanguage(rawValue: Bundle.main.preferredLocalizations.first ?? "") ?? .english
    var locale: Locale { Locale(identifier: rawValue) }
    var engineFlags: [String] { self == .english ? ["--english"] : [] }

    func chineseLabel(_ label: String) -> String {
        guard self == .traditional else { return label }
        return label.applyingTransform(StringTransform("Hans-Hant"), reverse: false) ?? label
    }
}

func tr(_ zh: String, _ en: String, traditional: String? = nil) -> String {
    switch InterfaceLanguage.current {
    case .english: return en
    case .simplified: return zh
    case .traditional: return traditional ?? InterfaceLanguage.traditional.chineseLabel(zh)
    }
}

let appDisplayName = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
    ?? tr("声芽", "Whisprout")
