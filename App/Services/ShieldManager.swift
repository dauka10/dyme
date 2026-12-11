import Foundation
import FamilyControls
import ManagedSettings

/// Applies / removes shields on the user's Detour selection.
enum ShieldManager {
    private static let store = ManagedSettingsStore(named: .focus)

    static func applyShield() {
        let detours = SelectionStore.load(.detour)
        store.shield.applications = detours.applicationTokens.isEmpty ? nil : detours.applicationTokens
        store.shield.applicationCategories = detours.categoryTokens.isEmpty
            ? nil : .specific(detours.categoryTokens)
        store.shield.webDomains = detours.webDomainTokens.isEmpty ? nil : detours.webDomainTokens
        store.shield.webDomainCategories = detours.categoryTokens.isEmpty
            ? nil : .specific(detours.categoryTokens)
    }

    static func removeShield() {
        store.clearAllSettings()
    }
}
