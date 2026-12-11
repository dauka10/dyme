import ManagedSettings
import DymeCore

/// Handles shield button taps. Each tap becomes a `shieldEncounter` signal for the evaluation engine.
///
/// - Primary ("Back to work"): resisted → close the app.
/// - Secondary ("I really need it"): logged as not resisted, but the shield **stays**.
///   Only the physical sticker ends a session, and that's the commitment device.
final class ShieldActionExtension: ShieldActionDelegate {
    private let system = EvaluationSystem()

    override func handle(action: ShieldAction, for application: ApplicationToken,
                         completionHandler: @escaping (ShieldActionResponse) -> Void) {
        completionHandler(handle(action))
    }

    override func handle(action: ShieldAction, for webDomain: WebDomainToken,
                         completionHandler: @escaping (ShieldActionResponse) -> Void) {
        completionHandler(handle(action))
    }

    override func handle(action: ShieldAction, for category: ActivityCategoryToken,
                         completionHandler: @escaping (ShieldActionResponse) -> Void) {
        completionHandler(handle(action))
    }

    private func handle(_ action: ShieldAction) -> ShieldActionResponse {
        switch action {
        case .primaryButtonPressed:
            _ = try? system.record(Signal(kind: .shieldEncounter(resisted: true)))
            return .close
        case .secondaryButtonPressed:
            _ = try? system.record(Signal(kind: .shieldEncounter(resisted: false)))
            return .defer
        @unknown default:
            return .close
        }
    }
}
