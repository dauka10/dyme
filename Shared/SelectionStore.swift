import Foundation
import FamilyControls
import ManagedSettings
import DymeCore

/// Persists the user's FamilyActivitySelections in the App Group so the app and
/// extensions see the same "Detour" and "Aligned" sets.
///
/// Tokens are opaque: we can render them with `Label(token)` but can never learn the app's
/// name or bundle ID. That's why the *user* classifies apps, not us.
enum SelectionStore {
    enum Kind: String { case detour, aligned }

    static func load(_ kind: Kind) -> FamilyActivitySelection {
        guard let data = AppGroup.defaults.data(forKey: key(kind)),
              let sel = try? JSONDecoder().decode(FamilyActivitySelection.self, from: data)
        else { return FamilyActivitySelection() }
        return sel
    }

    static func save(_ selection: FamilyActivitySelection, as kind: Kind) {
        if let data = try? JSONEncoder().encode(selection) {
            AppGroup.defaults.set(data, forKey: key(kind))
        }
    }

    private static func key(_ kind: Kind) -> String { "dyme.selection.\(kind.rawValue)" }
}

extension ManagedSettingsStore.Name {
    /// The store shielding Detour apps while an NFC focus session is active.
    static let focus = Self("dyme.focus")
}
