import Foundation
import FamilyControls
import ManagedSettings
import CoreImage.CIFilterBuiltins
import UIKit
import DymeCore

/// Each QR lock has its own app selection and its own ManagedSettingsStore, so locks are independent of
/// each other and of NFC focus sessions (removing one never lifts another's shield).
enum QRLockShield {
    static func selection(for lockID: String) -> FamilyActivitySelection {
        guard let data = AppGroup.defaults.data(forKey: key(lockID)),
              let sel = try? JSONDecoder().decode(FamilyActivitySelection.self, from: data)
        else { return FamilyActivitySelection() }
        return sel
    }

    static func saveSelection(_ selection: FamilyActivitySelection, for lockID: String) {
        if let data = try? JSONEncoder().encode(selection) { AppGroup.defaults.set(data, forKey: key(lockID)) }
    }

    static func removeSelection(for lockID: String) {
        AppGroup.defaults.removeObject(forKey: key(lockID))
    }

    static func apply(lockID: String) {
        let sel = selection(for: lockID)
        let store = ManagedSettingsStore(named: .qrLock(lockID))
        store.shield.applications = sel.applicationTokens.isEmpty ? nil : sel.applicationTokens
        store.shield.applicationCategories = sel.categoryTokens.isEmpty ? nil : .specific(sel.categoryTokens)
        store.shield.webDomains = sel.webDomainTokens.isEmpty ? nil : sel.webDomainTokens
        store.shield.webDomainCategories = sel.categoryTokens.isEmpty ? nil : .specific(sel.categoryTokens)
    }

    static func remove(lockID: String) {
        ManagedSettingsStore(named: .qrLock(lockID)).clearAllSettings()
    }

    static func itemCount(_ s: FamilyActivitySelection) -> Int {
        s.applicationTokens.count + s.categoryTokens.count + s.webDomainTokens.count
    }

    private static func key(_ id: String) -> String { "dyme.qr.selection.\(id)" }
}

extension ManagedSettingsStore.Name {
    static func qrLock(_ id: String) -> Self { Self("dyme.qr.\(id)") }
}

/// Renders a QR code image for printing or saving.
enum QRImage {
    private static let context = CIContext()

    static func make(_ string: String, scale: CGFloat = 12) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: scale, y: scale)),
              let cg = context.createCGImage(output, from: output.extent)
        else { return nil }
        return UIImage(cgImage: cg)
    }

    /// A printable card: title, the code, and a caption. Used for sharing and printing.
    static func card(_ string: String, title: String, caption: String) -> UIImage? {
        guard let code = make(string) else { return nil }
        let size = CGSize(width: 900, height: 1100)
        return UIGraphicsImageRenderer(size: size).image { _ in
            UIColor.white.setFill()
            UIRectFill(CGRect(origin: .zero, size: size))
            let center = NSMutableParagraphStyle(); center.alignment = .center
            (title as NSString).draw(in: CGRect(x: 40, y: 50, width: 820, height: 90), withAttributes: [
                .font: UIFont.systemFont(ofSize: 56, weight: .bold), .foregroundColor: UIColor.black, .paragraphStyle: center])
            code.draw(in: CGRect(x: 150, y: 170, width: 600, height: 600))
            (caption as NSString).draw(in: CGRect(x: 60, y: 820, width: 780, height: 240), withAttributes: [
                .font: UIFont.systemFont(ofSize: 34), .foregroundColor: UIColor.darkGray, .paragraphStyle: center])
        }
    }
}
