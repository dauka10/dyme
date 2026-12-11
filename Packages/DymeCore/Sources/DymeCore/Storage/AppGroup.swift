import Foundation

/// Shared container used by the app and all extensions.
/// Must match `com.apple.security.application-groups` in every target's entitlements.
public enum AppGroup {
    public static let identifier = "group.com.dyme.focus"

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
