import SwiftUI
import AVFoundation

/// Full-screen QR scanner opened by the raised centre button in the tab bar.
/// Uses `QRScannerView` (App/Services/QRScanner.swift), which recognises QR codes only.
struct QRScanScreen: View {
    let onCode: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var access = AVCaptureDevice.authorizationStatus(for: .video)

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if !QRScannerView.cameraAvailable {
                notice("No camera on this device.", showSettings: false)
            } else {
                switch access {
                case .authorized:
                    QRScannerView { code in
                        dismiss()
                        onCode(code)
                    }
                    .ignoresSafeArea()
                    Viewfinder()
                case .notDetermined:
                    ProgressView().tint(.white).task {
                        _ = await AVCaptureDevice.requestAccess(for: .video)
                        access = AVCaptureDevice.authorizationStatus(for: .video)
                    }
                default:
                    notice("Dyme needs the camera to scan QR codes.", showSettings: true)
                }
            }

            VStack {
                HStack {
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.headline).padding(12)
                            .background(.ultraThinMaterial, in: Circle())
                    }
                    .accessibilityLabel("Close scanner")
                }
                Spacer()
                Text("Point at a Dyme QR code")
                    .font(.callout.weight(.medium))
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(.ultraThinMaterial, in: Capsule())
            }
            .foregroundStyle(.white)
            .padding()
        }
    }

    private func notice(_ text: String, showSettings: Bool) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "camera.fill").font(.largeTitle)
            Text(text).multilineTextAlignment(.center)
            if showSettings {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .foregroundStyle(.white)
        .padding(32)
    }
}

/// Dimmed screen with a clear rounded square in the middle.
private struct Viewfinder: View {
    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height) * 0.68
            let rect = CGRect(x: (geo.size.width - side) / 2, y: (geo.size.height - side) / 2, width: side, height: side)
            ZStack {
                Path { p in
                    p.addRect(CGRect(origin: .zero, size: geo.size))
                    p.addRoundedRect(in: rect, cornerSize: CGSize(width: 24, height: 24))
                }
                .fill(Color.black.opacity(0.5), style: FillStyle(eoFill: true))
                RoundedRectangle(cornerRadius: 24)
                    .stroke(Color.white, lineWidth: 3)
                    .frame(width: side, height: side)
                    .position(x: rect.midX, y: rect.midY)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Raised round button over the middle of the tab bar.
struct ScanButton: View {
    let action: () -> Void
    /// How far the button's bottom sits above the bottom safe-area edge.
    static let bottomOffset: CGFloat = 12

    var body: some View {
        Button(action: action) {
            Image(systemName: "qrcode")
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 68, height: 68)
                .background(
                    Circle().fill(LinearGradient(colors: [Color.accentColor.opacity(0.7), Color.accentColor],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                )
                .shadow(color: Color.accentColor.opacity(0.45), radius: 14, y: 6)
        }
        .buttonStyle(.plain)
        .padding(.bottom, Self.bottomOffset)
        .accessibilityLabel("Scan QR code")
    }
}
