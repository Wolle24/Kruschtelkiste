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
    @State private var tab = Page.places

    enum Page { case places, scan, reorder, search }

    var body: some View {
        tabs
            .minimizingTabBar()
            .task(id: session.revision) { await session.attempt(session.loadShared) }
    }

    @ViewBuilder
    private var tabs: some View {
        if #available(iOS 18, *) {
            TabView(selection: $tab) {
                Tab("Orte", systemImage: "archivebox", value: Page.places) { PlacesView() }
                Tab("Scannen", systemImage: "qrcode.viewfinder", value: Page.scan) { ScanView(visible: tab == .scan) }
                Tab("Bestellen", systemImage: "cart", value: Page.reorder) { ReorderView() }.badge(session.lowItems)
                Tab(value: Page.search, role: .search) { SearchView() }
            }
            // On iPad the lists have a column of their own; a second one for the tabs would be too much.
            .tabViewStyle(.tabBarOnly)
        } else {
            TabView(selection: $tab) {
                PlacesView().tabItem { Label("Orte", systemImage: "archivebox") }.tag(Page.places)
                ScanView(visible: tab == .scan).tabItem { Label("Scannen", systemImage: "qrcode.viewfinder") }.tag(Page.scan)
                ReorderView().tabItem { Label("Bestellen", systemImage: "cart") }.tag(Page.reorder).badge(session.lowItems)
                SearchView().tabItem { Label("Suchen", systemImage: "magnifyingglass") }.tag(Page.search)
            }
        }
    }
}

private extension View {
    /// Leaves more room for long lists while scrolling.
    @ViewBuilder
    func minimizingTabBar() -> some View {
        if #available(iOS 26, *) { tabBarMinimizeBehavior(.onScrollDown) } else { self }
    }
}
