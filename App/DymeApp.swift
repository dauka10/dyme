import SwiftUI
import DymeCore

@main
struct DymeApp: App {
    @StateObject private var model = AppModel()
    @StateObject private var store = Store()
    @StateObject private var groups = GroupsModel()
    @StateObject private var behavior = BehaviorModel()
    @StateObject private var detourDemo = DetourDemoRunner()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .environmentObject(store)
                .environmentObject(groups)
                .environmentObject(behavior)
                .environmentObject(detourDemo)
                // Background NFC tag read → iOS opens dyme://tag/v1/... → toggle the session.
                .onOpenURL { model.handleTag(url: $0) }
                // Dynamic Island: follow the running session and today's rating change.
                .task {
                    syncLiveActivity()
                    #if DEBUG
                    // `-detourDemo instagram|linkedin` (screen recordings) starts the detour demo on launch.
                    if let raw = UserDefaults.standard.string(forKey: "detourDemo"), let app = DetourDemo.App(rawValue: raw) {
                        try? await Task.sleep(for: .seconds(2))
                        detourDemo.start(app, behavior: behavior)
                    }
                    #endif
                }
                .onChange(of: model.activeSession) { _, _ in syncLiveActivity() }
                .onChange(of: behavior.today?.delta) { _, _ in syncLiveActivity() }
                .onReceive(NotificationCenter.default.publisher(for: .dymeSessionChanged)) { _ in model.refresh() }
                .onChange(of: phase) { _, p in
                    guard p == .active else { return }
                    model.refresh()
                    detourDemo.appBecameActive()
                    Task { await behavior.refresh(screenTimeAvailable: model.authorized || DemoFlag.isOn) }
                }
        }
    }
}

extension DymeApp {
    private func syncLiveActivity() {
        LiveActivityManager.sync(session: model.activeSession,
                                 goalTitle: model.goal?.title ?? "Focus",
                                 ratingChange: behavior.today?.delta)
    }
}

/// `-demo YES` in any build (the seeding itself is debug-only, see DemoData). Always on in the demo build.
enum DemoFlag { static var isOn: Bool { DemoBuild.isOn || UserDefaults.standard.bool(forKey: "demo") } }

/// The TestFlight demo build (`DymeDemo` target): sample data, no Screen Time entitlement, so no blocking.
enum DemoBuild {
    #if DEMO_BUILD
    static let isOn = true
    #else
    static let isOn = false
    #endif
}

struct RootView: View {
    @EnvironmentObject var model: AppModel
    // `-tab N` launch argument (debug/screenshots) picks the starting tab.
    @State private var tab = UserDefaults.standard.integer(forKey: "tab")
    @State private var scanning = false
    /// Empty middle tab under the raised QR button; selecting it opens the scanner instead.
    private static let scanTab = 99

    var body: some View {
        TabView(selection: Binding(
            get: { tab },
            set: { if $0 == Self.scanTab { scanning = true } else { tab = $0 } }
        )) {
            NavigationStack { HomeView() }
                .tabItem { Label("Main", systemImage: "target") }.tag(0)
            NavigationStack { GroupsView() }
                .tabItem { Label("Groups", systemImage: "person.3") }.tag(1)
            // Locks and QR scanning need Screen Time, which the demo build doesn't have.
            if !DemoBuild.isOn {
                Color.clear
                    .tabItem { Text(" ") }.tag(Self.scanTab)
                    .accessibilityHidden(true)
                NavigationStack { QRCodeView() }
                    .tabItem { Label("Locks", systemImage: "lock") }.tag(2)
            }
            NavigationStack { SettingsView() }
                .tabItem { Label("Settings", systemImage: "gearshape") }.tag(3)
        }
        .overlay(alignment: .bottom) {
            if !DemoBuild.isOn { ScanButton { scanning = true } }
        }
        .fullScreenCover(isPresented: $scanning) {
            QRScanScreen { model.handleQR(string: $0) }
        }
        .alert(model.message ?? "", isPresented: Binding(
            get: { model.message != nil }, set: { if !$0 { model.message = nil } }
        )) { Button("OK", role: .cancel) {} }
    }
}
