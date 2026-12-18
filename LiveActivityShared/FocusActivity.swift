import ActivityKit
import AppIntents
import DymeCore

/// The focus-session Live Activity (Dynamic Island + Lock Screen). Compiled by the app and the DymeWidgets extension.
/// Static: the goal's title. Changing: `FocusLiveState` (times and today's rating change; never Screen Time minutes).
struct FocusActivityAttributes: ActivityAttributes {
    typealias ContentState = FocusLiveState
    var goalTitle: String
}

/// The island's End button. A `LiveActivityIntent` runs in the app's process, so ending goes through
/// `FocusSessionController.end` like every other way of ending a session.
struct EndFocusIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "End focus"
    static var isDiscoverable = false

    init() {}

    func perform() async throws -> some IntentResult {
        #if !WIDGET_EXTENSION
        await FocusActions.endFromLiveActivity()
        #endif
        return .result()
    }
}

/// The detour demo's Live Activity: a 15-second countdown (standing for one hour) in Instagram or LinkedIn,
/// then the engine's verdict on that hour. See `DetourDemo`.
struct DetourActivityAttributes: ActivityAttributes {
    typealias ContentState = DetourDemo.LiveState
}
