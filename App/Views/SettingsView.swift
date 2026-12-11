import SwiftUI
import FamilyControls

struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    @State private var pickingDetours = false
    @State private var pickingAligned = false

    var body: some View {
        List {
            Section("Screen Time") {
                if model.authorized {
                    Label("Access granted", systemImage: "checkmark.shield")
                } else {
                    Button("Allow Screen Time access") { Task { await model.requestAuthorization() } }
                }
            }

            Section {
                Button("Choose detour apps (\(count(model.detourSelection)))") { pickingDetours = true }
                Button("Choose goal-aligned apps (\(count(model.alignedSelection)))") { pickingAligned = true }
            } header: {
                Text("Your apps")
            } footer: {
                Text("Detours are shielded during focus sessions. Time in aligned apps raises your score. iOS keeps these choices private, even from Dyme.")
            }
            .disabled(!model.authorized)

            Section("Stickers") {
                Button("Pair a new sticker") { model.pairNewSticker() }
                    .disabled(!NFCService.isAvailable)
                Text("\(model.tags.pairedTagIDs.count) paired").foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Setup")
        .familyActivityPicker(isPresented: $pickingDetours, selection: $model.detourSelection)
        .familyActivityPicker(isPresented: $pickingAligned, selection: $model.alignedSelection)
    }

    private func count(_ s: FamilyActivitySelection) -> Int {
        s.applicationTokens.count + s.categoryTokens.count + s.webDomainTokens.count
    }
}
