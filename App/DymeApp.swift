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

    var body: some View {
        TabView {
            NavigationStack { HomeView() }
                .tabItem { Label("Today", systemImage: "target") }
            NavigationStack { CalendarView() }
                .tabItem { Label("Calendar", systemImage: "calendar") }
            NavigationStack { ReaderLibraryView() }
                .tabItem { Label("Read", systemImage: "doc.text.magnifyingglass") }
            NavigationStack { SettingsView() }
                .tabItem { Label("Setup", systemImage: "gearshape") }
        }
        .alert(model.message ?? "", isPresented: Binding(
            get: { model.message != nil }, set: { if !$0 { model.message = nil } }
        )) { Button("OK", role: .cancel) {} }
    }
}
