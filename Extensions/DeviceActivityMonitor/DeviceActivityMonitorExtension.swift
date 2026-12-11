import DeviceActivity
import Foundation
import DymeCore

/// Receives cumulative-usage thresholds scheduled by `ActivityMonitor` and turns them into signals.
///
/// Caveats from docs/OPPORTUNITIES.md: developers report that thresholds sometimes fire
/// early or not at all on some iOS 26 builds, and that App Group writes from this extension
/// need on-device verification. Treat these signals as best-effort.
final class DeviceActivityMonitorExtension: DeviceActivityMonitor {
    private let system = EvaluationSystem()

    override func eventDidReachThreshold(_ event: DeviceActivityEvent.Name, activity: DeviceActivityName) {
        super.eventDidReachThreshold(event, activity: activity)
        guard let (kind, delta) = MonitorEvents.parse(event) else { return }
        let signal: Signal.Kind = kind == .detour
            ? .detourUsage(minutes: delta, source: .deviceActivityThreshold)
            : .alignedUsage(minutes: delta, source: .deviceActivityThreshold)
        _ = try? system.record(Signal(kind: signal))
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        // Close out the day so the calendar entry is final even if the app isn't opened.
        _ = try? system.reevaluate(day: DayKey(Date().addingTimeInterval(-60)))
    }
}
