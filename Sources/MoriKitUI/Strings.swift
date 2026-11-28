import Foundation

/// Localized strings used by MoriKitUI, looked up for an explicit `Locale`.
///
/// The string tables live in `Resources/Localizable.xcstrings` (English source, Japanese). Lookup
/// follows the SwiftUI environment locale rather than the process language, so a host app that
/// only declares English can still show Japanese with `.environment(\.locale, Locale(identifier: "ja"))`.
struct MoriStrings {
    let locale: Locale

    /// The `.lproj` bundle best matching `locale` (language code, falling back to English).
    static func tableBundle(for locale: Locale) -> Bundle {
        let candidates = [locale.language.languageCode?.identifier, "en"].compactMap { $0 }
        for code in candidates {
            if let path = Bundle.module.path(forResource: code, ofType: "lproj"),
               let b = Bundle(path: path) { return b }
        }
        return Bundle.module
    }

    /// Looks up `key` in the table for `locale`; returns the key itself when missing.
    static func lookup(_ key: String, locale: Locale) -> String {
        tableBundle(for: locale).localizedString(forKey: key, value: key, table: nil)
    }

    private func t(_ key: String) -> String { Self.lookup(key, locale: locale) }

    var before: String { t("Before") }
    var after: String { t("After") }
    var mesh: String { t("Mesh") }
    var landmarks: String { t("Landmarks") }
    var computing: String { t("Computing…") }
    var moveSliders: String { t("Move a slider to see what changed") }
    var dividerA11y: String { t("Before and after divider") }

    var eyeSize: String { t("Eye size") }
    var faceWidth: String { t("Face width") }
    var skinSmoothing: String { t("Skin smoothing") }
    var blush: String { t("Blush") }

    var explainEye: String { t("Pushes the area around the eyes outward") }
    var explainSlim: String { t("Pulls both sides of the jaw inward") }
    var explainSkin: String { t("Blurs fine skin texture") }
    var explainBlush: String { t("Overlays a soft pink on the cheeks") }

    func face(_ n: Int) -> String { String(format: t("Face %lld"), n) }
    func signedPercent(_ v: Double) -> String { String(format: "%+.0f%%", v * 100) }
    func percent(_ v: Double) -> String { String(format: "%.0f%%", v * 100) }
}
