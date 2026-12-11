import Foundation
import DeviceActivity

/// Event naming shared by the app (which schedules) and the monitor extension (which receives).
/// Name format: "<kind>.<cumulativeMinutes>", e.g. "detour.15".
enum MonitorEvents {
    enum Kind: String { case detour, aligned }

    static let detourThresholds = [5, 15, 30, 60, 90, 120, 180]
    static let alignedThresholds = [15, 30, 60, 90, 120, 180, 240]

    static func name(_ kind: Kind, minutes: Int) -> DeviceActivityEvent.Name {
        .init("\(kind.rawValue).\(minutes)")
    }

    /// Parses an event name into (kind, minutes added since the previous threshold).
    static func parse(_ name: DeviceActivityEvent.Name) -> (Kind, deltaMinutes: Double)? {
        let parts = name.rawValue.split(separator: ".")
        guard parts.count == 2, let kind = Kind(rawValue: String(parts[0])), let m = Int(parts[1]) else { return nil }
        let list = kind == .detour ? detourThresholds : alignedThresholds
        guard let i = list.firstIndex(of: m) else { return nil }
        let previous = i == 0 ? 0 : list[i - 1]
        return (kind, Double(m - previous))
    }
}
