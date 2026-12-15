import SwiftUI
import AVFoundation
import DymeCore

/// QR tab: scan a printed block code to shield apps, or the matching unblock code to lift it.
struct QRCodeView: View {
    @EnvironmentObject var model: AppModel
    @State private var scanning = false
    @State private var cameraDenied = AVCaptureDevice.authorizationStatus(for: .video) == .denied

    var body: some View {
        List {
            Section {
                Button { startScan() } label: {
                    Label("Scan a QR code", systemImage: "qrcode.viewfinder")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            } footer: {
                if cameraDenied {
                    Text("Camera access is off. Turn it on in the Settings app → Dyme, or scan with the Camera app.")
                        .foregroundStyle(.red)
                } else {
                    Text("Scan a block code to shield its apps. Only its unblock code lifts the shield, so keep that one somewhere inconvenient.")
                }
            }

            Section("Your locks") {
                if model.qrLocks.isEmpty {
                    Text("No locks yet. Make one in Settings → QR locks, then print its two codes.")
                        .foregroundStyle(.secondary)
                }
                ForEach(model.qrLocks) { lock in
                    HStack {
                        Image(systemName: lock.isBlocking ? "lock.fill" : "lock.open")
                            .foregroundStyle(lock.isBlocking ? .red : .green)
                            .frame(width: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(lock.name)
                            Text("\(QRLockShield.itemCount(QRLockShield.selection(for: lock.id))) apps & sites")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(lock.isBlocking ? "Blocked" : "Open")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(lock.isBlocking ? .red : .secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
            }

            if !model.authorized {
                Section {
                    Button("Allow Screen Time access") { Task { await model.requestAuthorization() } }
                } footer: {
                    Text("Needed to block apps.")
                }
            }
        }
        .navigationTitle("QR code")
        .onAppear { model.reloadQRLocks() }
        .fullScreenCover(isPresented: $scanning) {
            ScanSheet { code in
                scanning = false
                model.handleQR(string: code)
            }
        }
    }

    private func startScan() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: scanning = true
        case .notDetermined:
            Task {
                let granted = await AVCaptureDevice.requestAccess(for: .video)
                cameraDenied = !granted
                scanning = granted
            }
        default: cameraDenied = true
        }
    }
}

private struct ScanSheet: View {
    @Environment(\.dismiss) private var dismiss
    let onCode: (String) -> Void

    var body: some View {
        ZStack {
            if QRScannerView.cameraAvailable {
                QRScannerView(onCode: onCode).ignoresSafeArea()
            } else {
                Color.black.ignoresSafeArea()
                Text("No camera on this device.").foregroundStyle(.white)
            }
            RoundedRectangle(cornerRadius: 24)
                .stroke(.white.opacity(0.9), lineWidth: 3)
                .frame(width: 250, height: 250)
                .accessibilityHidden(true)
            VStack {
                HStack {
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark.circle.fill").font(.largeTitle).symbolRenderingMode(.hierarchical)
                    }
                    .foregroundStyle(.white)
                    .accessibilityLabel("Close scanner")
                }
                Spacer()
                Text("Point at a Dyme block or unblock code")
                    .font(.headline).foregroundStyle(.white)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(.black.opacity(0.5), in: Capsule())
            }
            .padding()
        }
    }
}
