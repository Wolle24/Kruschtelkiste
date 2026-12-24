import SwiftUI

extension EnvironmentValues {
    /// Closes a page that stands next to its list, where there is nothing to go back to.
    @Entry var closeColumn: CloseColumn?
}

/// Compared by its page, like `Reload`.
struct CloseColumn: Equatable {
    let page: Step
    let run: () -> Void

    static func == (a: CloseColumn, b: CloseColumn) -> Bool { a.page == b.page }
    func callAsFunction() { run() }
}

/// A list and the pages it opens: one after the other on iPhone, side by side on iPad.
/// Both share one path, so an open page stays open when the window changes its size.
struct Columns<Sidebar: View>: View {
    @Environment(\.horizontalSizeClass) private var width
    let empty: String
    let symbol: String
    /// Gets the selection for its list; on iPhone there is none.
    @ViewBuilder let sidebar: (Binding<Step?>?) -> Sidebar

    @State private var path: [Step] = []

    private var selection: Binding<Step?> {
        Binding { path.first } set: { if let step = $0 { path = [step] } }
    }

    /// What was opened from the selected page.
    private var further: Binding<[Step]> {
        Binding { Array(path.dropFirst()) } set: { path = path.prefix(1) + $0 }
    }

    var body: some View {
        // Large iPhones count as wide when turned sideways. Changing the layout then would close open forms and the camera.
        if width == .regular && UIDevice.current.userInterfaceIdiom == .pad {
            NavigationSplitView {
                sidebar(selection).ignoresSafeArea(.keyboard).navigationSplitViewColumnWidth(min: 300, ideal: 340, max: 420)
            } detail: {
                NavigationStack(path: further) {
                    Group {
                        if let step = path.first {
                            RoutePage(route: step.route).id(step).environment(\.closeColumn, CloseColumn(page: step) { path = [] })
                        } else {
                            ContentUnavailableView(empty, systemImage: symbol).pageBackground()
                        }
                    }
                    .routes()
                }
            }
            .navigationSplitViewStyle(.balanced)
            // The columns would otherwise start below the status bar, with a visible edge above the list.
            .ignoresSafeArea(.container, edges: .top)
        } else {
            NavigationStack(path: $path) { sidebar(nil).routes() }
        }
    }
}

struct RoutePage: View {
    let route: Route

    var body: some View {
        switch route {
        case .place(let id): PlaceView(id: id)
        case .item(let id): ItemView(id: id)
        }
    }
}

extension View {
    /// Adds the pages that links can open.
    func routes() -> some View {
        navigationDestination(for: Step.self) { RoutePage(route: $0.route) }
    }

    /// The look of a list that opens pages, alone or in a column.
    @ViewBuilder
    func columnStyle(_ selection: Binding<Step?>?) -> some View {
        if selection == nil { listStyle(.insetGrouped) } else { listStyle(.sidebar) }
    }

    /// The gray behind grouped lists, up to every edge of the screen.
    /// These pages have no text fields of their own. iPadOS 27 can leave the space for a closed keyboard
    /// in tabs that were not visible, so the keyboard is left out altogether.
    func pageBackground() -> some View {
        frame(maxWidth: .infinity, maxHeight: .infinity)
            .ignoresSafeArea(.keyboard)
            .background { Color(.systemGroupedBackground).ignoresSafeArea() }
    }

    /// Keeps the rows of a list from getting too wide on large screens.
    func readableWidth() -> some View { modifier(ReadableWidth()) }
}

private struct ReadableWidth: ViewModifier {
    @State private var width: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .contentMargins(.horizontal, width > 800 ? (width - 760) / 2 : nil, for: .scrollContent)
            // Next to a list the space is narrow enough. The margins would also push the rows under that list,
            // which covers the edge of this page and counts as its safe area.
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.leading > 0 ? 0 : $0.size.width } action: { width = $0 }
    }
}
