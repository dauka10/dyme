import ActivityKit
import Foundation
import DymeCore

/// Builds the app's one `FocusSessionController` setup, so the app and the island's End button share it.
enum FocusActions {
    static func makeController(system: EvaluationSystem = EvaluationSystem()) -> FocusSessionController {
        let c = FocusSessionController(system: system)
        #if !DEMO_BUILD
        c.applyShield = { ShieldManager.applyShield() }
        c.removeShield = { ShieldManager.removeShield() }
        #endif
        return c
    }

    /// The Dynamic Island's End button.
    @MainActor static func endFromLiveActivity() {
        _ = try? makeController().end()
        LiveActivityManager.sync(session: nil, goalTitle: "", ratingChange: nil)
        NotificationCenter.default.post(name: .dymeSessionChanged, object: nil)
    }
}

extension Notification.Name {
    /// A session started or ended outside the app's screens (the Dynamic Island).
    static let dymeSessionChanged = Notification.Name("dyme.sessionChanged")
}

/// Keeps exactly one Live Activity in step with the running focus session. Safe to call as often as you like.
@MainActor
enum LiveActivityManager {
    static func sync(session: FocusSessionController.Active?, goalTitle: String, ratingChange: Double?) {
        let running = Activity<FocusActivityAttributes>.activities
        guard let session else {
            for activity in running { Task { await activity.end(nil, dismissalPolicy: .immediate) } }
            return
        }
        let state = FocusLiveState(session: session, ratingChange: ratingChange)
        let content = ActivityContent(state: state, staleDate: nil)
        if let current = running.first {
            if current.content.state != state { Task { await current.update(content) } }
            for extra in running.dropFirst() { Task { await extra.end(nil, dismissalPolicy: .immediate) } }
        } else if ActivityAuthorizationInfo().areActivitiesEnabled {
            _ = try? Activity.request(attributes: FocusActivityAttributes(goalTitle: goalTitle),
                                      content: content, pushType: nil)
        }
    }
}
