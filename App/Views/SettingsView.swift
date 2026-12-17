import SwiftUI
import FamilyControls

struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var behavior: BehaviorModel
    @State private var pickingDetours = false
    @State private var pickingAligned = false
    @State private var classroomCode = ""
    @State private var codeRejected = false

    var body: some View {
        List {
            if DemoBuild.isOn {
                Section {
                    Label("Demo version", systemImage: "sparkles")
                } footer: {
                    Text("This TestFlight build shows sample days. Blocking apps with Screen Time is in the full app, which waits for Apple's approval.")
                }
            } else {
                Section("Screen Time") {
                    if model.authorized {
                        Label("Access granted", systemImage: "checkmark.shield")
                    } else {
                        Button("Allow Screen Time access") { Task { await model.requestAuthorization() } }
                    }
                }
            }

            Section {
                if DemoBuild.isOn {
                    Label("Sample Health data", systemImage: "heart.text.square")
                } else if !HealthService.isAvailable {
                    Text("Apple Health isn't available on this device.").foregroundStyle(.secondary)
                } else if behavior.healthRequested {
                    Label("Connected", systemImage: "heart.text.square")
                    Text("To change what Dyme can read: Settings app → Health → Data Access & Devices → Dyme.")
                        .font(.footnote).foregroundStyle(.secondary)
                } else {
                    Button("Connect Apple Health") { Task { await behavior.connectHealth() } }
                }
                NavigationLink("Daily goals") { BehaviorGoalsView() }
            } header: {
                Text("Apple Health")
            } footer: {
                Text("Calories, steps, exercise, sleep, and whether your watch was worn. Read on this iPhone only, to rate your day.")
            }

            if !DemoBuild.isOn {
                Section {
                    Button("Choose detour apps (\(count(model.detourSelection)))") { pickingDetours = true }
                    Button("Choose goal-aligned apps (\(count(model.alignedSelection)))") { pickingAligned = true }
                } header: {
                    Text("Your apps")
                } footer: {
                    Text("Detours are shielded during focus sessions. Time in aligned apps raises your score. iOS keeps these choices private, even from Dyme.")
                }
                .disabled(!model.authorized)
            }

            if !DemoBuild.isOn {
                QRLocksSection()

                Section {
                    Button("Pair a new sticker") { model.pairNewSticker() }
                        .disabled(!NFCService.isAvailable)
                    Text("\(model.tags.pairedTagIDs.count) paired").foregroundStyle(.secondary)
                } header: {
                    Text("Personal stickers")
                } footer: {
                    Text("Any blank NTAG213/215/216 sticker. Good for your own desk.")
                }

                Section {
                    if model.classroomConfigured {
                        Label("Classroom stickers enabled", systemImage: "checkmark.seal")
                        Button("Remove classroom code", role: .destructive) { model.removeClassroomCode() }
                    } else {
                        TextField("dyme424:…:…", text: $classroomCode, axis: .vertical)
                            .font(.footnote.monospaced())
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Button("Save code") {
                            codeRejected = !model.setClassroomCode(classroomCode)
                            if !codeRejected { classroomCode = "" }
                        }
                        .disabled(classroomCode.isEmpty)
                        if codeRejected {
                            Text("That isn't a valid setup code.").foregroundStyle(.red).font(.footnote)
                        }
                    }
                } header: {
                    Text("Classroom stickers")
                } footer: {
                    Text("NTAG 424 DNA stickers make a new signed code on every tap, so they can't be copied. Your teacher gives you the setup code.")
                }
            }
        }
        .navigationTitle("Settings")
        .alert(behavior.message ?? "", isPresented: Binding(
            get: { behavior.message != nil }, set: { if !$0 { behavior.message = nil } }
        )) { Button("OK", role: .cancel) {} }
        .familyActivityPicker(isPresented: $pickingDetours, selection: $model.detourSelection)
        .familyActivityPicker(isPresented: $pickingAligned, selection: $model.alignedSelection)
    }

    private func count(_ s: FamilyActivitySelection) -> Int {
        s.applicationTokens.count + s.categoryTokens.count + s.webDomainTokens.count
    }
}
