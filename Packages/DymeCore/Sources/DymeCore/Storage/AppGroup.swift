import Foundation

/// Shared container used by the app and all extensions.
/// Must match `com.apple.security.application-groups` in every target's entitlements.
public enum AppGroup {
    /// Read from the `DymeAppGroup` Info.plist key (← `DYME_APP_GROUP` build setting), so the
    /// bundle-ID prefix can change without code edits. The fallback is used by tests and macOS.
    public static let identifier: String =
        (Bundle.main.object(forInfoDictionaryKey: "DymeAppGroup") as? String).flatMap { $0.isEmpty ? nil : $0 }
        ?? "group.com.dyme.focus"

    /// The App Group container, or a temp-dir fallback (unit tests, macOS, missing entitlement).
    public static var containerURL: URL {
        if let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier) {
            return url
        }
        let fallback = FileManager.default.temporaryDirectory.appendingPathComponent("DymeAppGroup", isDirectory: true)
        try? FileManager.default.createDirectory(at: fallback, withIntermediateDirectories: true)
        return fallback
    }

    public static var defaults: UserDefaults {
        UserDefaults(suiteName: identifier) ?? .standard
    }
}
