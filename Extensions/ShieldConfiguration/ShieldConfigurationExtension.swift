import ManagedSettings
import ManagedSettingsUI
import UIKit
import DymeCore

/// Customises the shield shown over Detour apps and websites during a focus session.
/// Runs in its own process; it can read the App Group (the goal) but has no network access.
final class ShieldConfigurationExtension: ShieldConfigurationDataSource {
    override func configuration(shielding application: Application) -> ShieldConfiguration {
        make(name: application.localizedDisplayName)
    }

    override func configuration(shielding application: Application, in category: ActivityCategory) -> ShieldConfiguration {
        make(name: application.localizedDisplayName)
    }

    override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration {
        make(name: webDomain.domain)
    }

    override func configuration(shielding webDomain: WebDomain, in category: ActivityCategory) -> ShieldConfiguration {
        make(name: webDomain.domain)
    }

    private func make(name: String?) -> ShieldConfiguration {
        let goal = GoalStore.load()?.title ?? "your goal"
        return ShieldConfiguration(
            backgroundBlurStyle: .systemUltraThinMaterialDark,
            backgroundColor: UIColor.systemIndigo.withAlphaComponent(0.35),
            icon: UIImage(systemName: "target"),
            title: .init(text: "\(name ?? "This app") can wait", color: .white),
            subtitle: .init(text: QRLockRegistry.anyBlocking()
                ? "Blocked so you can work on \(goal). Scan your unblock QR code (or tap your sticker in a focus session) to open it."
                : "You're in a focus session for \(goal). Tap your sticker to end it.", color: .white),
            primaryButtonLabel: .init(text: "Back to work", color: .white),
            primaryButtonBackgroundColor: .systemIndigo,
            secondaryButtonLabel: .init(text: "I really need it", color: .white)
        )
    }
}
