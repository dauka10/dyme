import SwiftUI

@main
struct DymeApp: App {
    @StateObject private var model = AppModel()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                // Background NFC tag read → iOS opens dyme://tag/v1/... → toggle the session.
                .onOpenURL { model.handleTag(url: $0) }
                .onChange(of: phase) { _, p in if p == .active { model.refresh() } }
        }
    }
}

struct RootView: View {
    @EnvironmentObject var model: AppModel
    // `-tab N` launch argument (debug/screenshots) picks the starting tab.
    @State private var tab = UserDefaults.standard.integer(forKey: "tab")

    var body: some View {
        TabView(selection: $tab) {
            NavigationStack { HomeView() }
                .tabItem { Label("Today", systemImage: "target") }.tag(0)
            NavigationStack { CalendarView() }
                .tabItem { Label("Calendar", systemImage: "calendar") }.tag(1)
            NavigationStack { ReaderLibraryView() }
                .tabItem { Label("Read", systemImage: "doc.text.magnifyingglass") }.tag(2)
            NavigationStack { SettingsView() }
                .tabItem { Label("Setup", systemImage: "gearshape") }.tag(3)
        }
        .alert(model.message ?? "", isPresented: Binding(
            get: { model.message != nil }, set: { if !$0 { model.message = nil } }
        )) { Button("OK", role: .cancel) {} }
    }
}
