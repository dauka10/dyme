import SwiftUI
import FamilyControls
import DymeCore

/// Settings section listing QR locks, with a button to make a new one.
struct QRLocksSection: View {
    @EnvironmentObject var model: AppModel
    @State private var creating = false

    var body: some View {
        Section {
            ForEach(model.qrLocks) { lock in
                NavigationLink { QRLockDetailView(lockID: lock.id) } label: {
                    Label(lock.name, systemImage: lock.isBlocking ? "lock.fill" : "qrcode")
                }
            }
            Button { creating = true } label: { Label("New QR lock", systemImage: "plus.circle") }
                .disabled(!model.authorized)
        } header: {
            Text("QR locks")
        } footer: {
            Text("A lock has two codes: one blocks the apps you choose, the other unblocks them. Print both and keep the unblock code somewhere you have to walk to.")
        }
        .sheet(isPresented: $creating) { NewQRLockSheet() }
    }
}

private struct NewQRLockSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var selection = FamilyActivitySelection()
    @State private var picking = false

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name (e.g. Social media)", text: $name)
                Button("Choose apps to block (\(QRLockShield.itemCount(selection)))") { picking = true }
            }
            .navigationTitle("New QR lock")
            .navigationBarTitleDisplayMode(.inline)
            .familyActivityPicker(isPresented: $picking, selection: $selection)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        model.createQRLock(name: name.trimmingCharacters(in: .whitespaces), selection: selection)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || QRLockShield.itemCount(selection) == 0)
                }
            }
        }
    }
}

/// Shows a lock's block and unblock codes, ready to save, share or print.
struct QRLockDetailView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let lockID: String
    @State private var selection = FamilyActivitySelection()
    @State private var picking = false
    @State private var confirmDelete = false

    private var lock: QRLock? { model.qrLocks.first { $0.id == lockID } }

    var body: some View {
        List {
            if let lock {
                Section {
                    LabeledContent("Status", value: lock.isBlocking ? "Blocked" : "Open")
                    Button("Apps to block (\(QRLockShield.itemCount(selection)))") { picking = true }
                }

                codeSection(lock, .block,
                            title: "Block code",
                            caption: "Scan to block \(lock.name). Put it where you start working.")
                codeSection(lock, .unblock,
                            title: "Unblock code",
                            caption: "Scan to unblock \(lock.name). Keep it out of reach, e.g. with a friend or in another room.")

                Section {
                    Button("Delete lock", role: .destructive) { confirmDelete = true }
                        .disabled(lock.isBlocking)
                } footer: {
                    if lock.isBlocking { Text("Scan the unblock code before deleting this lock.") }
                }
            }
        }
        .navigationTitle(lock?.name ?? "QR lock")
        .onAppear { selection = QRLockShield.selection(for: lockID) }
        .familyActivityPicker(isPresented: $picking, selection: $selection)
        .onChange(of: selection) { _, new in
            if let lock, new != QRLockShield.selection(for: lockID) { model.updateQRLock(lock, selection: new) }
        }
        .confirmationDialog("Delete this lock?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if let lock { model.deleteQRLock(lock) }
                dismiss()
            }
        } message: {
            Text("Its printed codes will stop working.")
        }
    }

    @ViewBuilder
    private func codeSection(_ lock: QRLock, _ action: QRPayload.Action, title: String, caption: String) -> some View {
        let url = model.qr.payload(for: lock, action: action).url.absoluteString
        Section {
            VStack(spacing: 12) {
                if let image = QRImage.make(url) {
                    Image(uiImage: image)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: 220)
                        .accessibilityLabel("\(title) for \(lock.name)")
                }
                Text(caption).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                if let card = QRImage.card(url, title: "\(lock.name): \(action == .block ? "BLOCK" : "UNBLOCK")", caption: caption) {
                    ShareLink(item: Image(uiImage: card),
                              preview: SharePreview(title, image: Image(uiImage: card))) {
                        Label("Save, share or print", systemImage: "square.and.arrow.up")
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
        } header: {
            Text(title)
        }
    }
}
