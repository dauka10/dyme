import Foundation
import DeviceActivity
import FamilyControls

/// Schedules all-day monitoring so the DeviceActivityMonitor extension receives
/// cumulative usage thresholds for Detour and Aligned apps. The extension turns them into Signals.
enum ActivityMonitor {
    static let activity = DeviceActivityName("dyme.daily")

    /// Cumulative minutes at which an event fires. Keep in sync with the extension (it's shared code).
    static let detourThresholds = MonitorEvents.detourThresholds
    static let alignedThresholds = MonitorEvents.alignedThresholds

    static func start() throws {
        let schedule = DeviceActivitySchedule(
            intervalStart: DateComponents(hour: 0, minute: 0),
            intervalEnd: DateComponents(hour: 23, minute: 59),
            repeats: true
        )
        let detours = SelectionStore.load(.detour)
        let aligned = SelectionStore.load(.aligned)

        var events: [DeviceActivityEvent.Name: DeviceActivityEvent] = [:]
        for m in detourThresholds {
            events[MonitorEvents.name(.detour, minutes: m)] = DeviceActivityEvent(
                applications: detours.applicationTokens,
                categories: detours.categoryTokens,
                webDomains: detours.webDomainTokens,
                threshold: DateComponents(minute: m)
            )
        }
        for m in alignedThresholds {
            events[MonitorEvents.name(.aligned, minutes: m)] = DeviceActivityEvent(
                applications: aligned.applicationTokens,
                categories: aligned.categoryTokens,
                webDomains: aligned.webDomainTokens,
                threshold: DateComponents(minute: m)
            )
        }

        let center = DeviceActivityCenter()
        center.stopMonitoring([activity])
        try center.startMonitoring(activity, during: schedule, events: events)
    }
}
