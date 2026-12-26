import AppKit
import SwiftUI

enum AppLanguage: String, CaseIterable {
    case system
    case bulgarian = "bg"
    case german = "de"
    case english = "en"
    case spanish = "es"
    case french = "fr"
    case polish = "pl"
    case turkish = "tr"
    case greek = "el"
    case russian = "ru"
    case ukrainian = "uk"
    case hebrew = "he"
    case arabic = "ar"

    private static let key = "appLanguage"

    static var current: AppLanguage {
        UserDefaults.standard.string(forKey: key).flatMap(AppLanguage.init(rawValue:)) ?? .system
    }

    var title: String {
        switch self {
        case .system: String(localized: "System language")
        case .bulgarian: "Български"
        case .german: "Deutsch"
        case .english: "English"
        case .spanish: "Español"
        case .french: "Français"
        case .polish: "Polski"
        case .turkish: "Türkçe"
        case .greek: "Ελληνικά"
        case .russian: "Русский"
        case .ukrainian: "Українська"
        case .hebrew: "עברית"
        case .arabic: "العربية"
        }
    }

    func apply() {
        let defaults = UserDefaults.standard
        defaults.set(rawValue, forKey: Self.key)
        if self == .system {
            defaults.removeObject(forKey: "AppleLanguages")
        } else {
            defaults.set([rawValue], forKey: "AppleLanguages")
        }
    }

    static let isRightToLeft: Bool = {
        let code = Bundle.main.preferredLocalizations.first ?? "en"
        return Locale.Language(identifier: code).characterDirection == .rightToLeft
    }()
}

extension View {
    func appLayoutDirection() -> some View {
        environment(\.layoutDirection, AppLanguage.isRightToLeft ? .rightToLeft : .leftToRight)
    }
}

extension NSUserInterfaceLayoutDirection {
    static var app: NSUserInterfaceLayoutDirection { AppLanguage.isRightToLeft ? .rightToLeft : .leftToRight }
}
