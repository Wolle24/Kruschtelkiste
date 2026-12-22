import SwiftUI

@main
struct KruschtelkisteApp: App {
    @State private var session = Session()

    var body: some Scene {
        WindowGroup {
            RootView().environment(session)
        }
    }
}

struct RootView: View {
    @Environment(Session.self) private var session

    var body: some View {
        @Bindable var session = session
        Group {
            if session.server == nil {
                LoginView()
            } else {
                MainView()
            }
        }
        .alert("Das hat nicht geklappt", isPresented: Binding { session.problem != nil } set: { if !$0 { session.problem = nil } }) {
            Button("OK") {}
        } message: {
            Text(session.problem ?? "")
        }
    }
}

struct MainView: View {
    @Environment(Session.self) private var session
    @State private var tab = Tab.search

    enum Tab { case search, scan, places, reorder, more }

    var body: some View {
        TabView(selection: $tab) {
            SearchView().tabItem { Label("Suchen", systemImage: "magnifyingglass") }.tag(Tab.search)
            ScanView(visible: tab == .scan).tabItem { Label("Scannen", systemImage: "qrcode.viewfinder") }.tag(Tab.scan)
            PlacesView().tabItem { Label("Orte", systemImage: "archivebox") }.tag(Tab.places)
            ReorderView().tabItem { Label("Bestellen", systemImage: "cart") }.tag(Tab.reorder)
            MoreView().tabItem { Label("Mehr", systemImage: "ellipsis") }.tag(Tab.more)
        }
        .task(id: session.revision) { await session.attempt(session.loadPlaces) }
    }
}
