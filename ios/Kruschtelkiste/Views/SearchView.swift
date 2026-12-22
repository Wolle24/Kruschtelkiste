import SwiftUI

struct SearchView: View {
    @Environment(Session.self) private var session
    @State private var path: [Route] = []
    @State private var query = ""
    @State private var items: [FoundItem]?
    @State private var adding = false

    private var places: [TreeRow] {
        let words = query.lowercased().split(separator: " ")
        guard !words.isEmpty else { return [] }
        return TreeRow.rows(session.places).filter { row in
            words.allSatisfy { (row.place.name + " " + row.place.code).lowercased().contains($0) }
        }
    }

    private struct Search: Equatable { let query: String; let revision: Int }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                if !places.isEmpty {
                    Section("Orte") {
                        ForEach(places) { row in NavigationLink(row.path, value: Route.place(row.id)) }
                    }
                }
                if let items, !items.isEmpty {
                    Section("Artikel") {
                        ForEach(items) { found in
                            NavigationLink(value: Route.item(found.id)) { ItemRow(found: found) }
                        }
                    }
                }
            }
            .overlay {
                if items == nil {
                    ProgressView()
                } else if items?.isEmpty == true && places.isEmpty {
                    if query.isEmpty {
                        ContentUnavailableView("Noch ist alles leer", systemImage: "archivebox",
                                               description: Text("Lege zuerst unter „Orte“ einen Ort an."))
                    } else {
                        ContentUnavailableView.search(text: query)
                    }
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Name, Schlagwort oder Kurzcode")
            .navigationTitle("Suchen")
            .toolbar { Button("Artikel anlegen", systemImage: "plus") { adding = true } }
            .routes()
        }
        .task(id: Search(query: query, revision: session.revision)) {
            // Waits for a pause in typing; a new letter cancels this task.
            if items != nil { try? await Task.sleep(for: .milliseconds(200)) }
            guard !Task.isCancelled else { return }
            await session.attempt { items = try await session.get("/items", query: ["q": query]) }
        }
        .sheet(isPresented: $adding) { ItemForm(place: nil) }
    }
}

struct ReorderView: View {
    @Environment(Session.self) private var session

    var body: some View {
        NavigationStack {
            Loaded { try await session.get("/reorder") as [FoundItem] } page: { items in
                List(items) { found in
                    NavigationLink(value: Route.item(found.id)) {
                        HStack {
                            Thumb(name: found.item.photo)
                            Text(found.item.name)
                            Spacer()
                            Text("noch \(Format.amount(found.item.total, of: found.item))").foregroundStyle(.secondary)
                        }
                    }
                }
                .overlay {
                    if items.isEmpty {
                        ContentUnavailableView("Alles da", systemImage: "checkmark.circle",
                                               description: Text("Hier erscheinen Artikel, bei denen du das Erinnern eingeschaltet hast."))
                    }
                }
                .toolbar {
                    if !items.isEmpty {
                        ShareLink(item: items.map { "\($0.item.name) (noch \(Format.amount($0.item.total, of: $0.item)))" }.joined(separator: "\n"))
                    }
                }
            }
            .navigationTitle("Nachbestellen")
            .routes()
        }
    }
}

struct MoreView: View {
    @Environment(Session.self) private var session
    @State private var leaving = false

    var body: some View {
        NavigationStack {
            Form {
                if let url = session.server?.url {
                    Section {
                        LabeledContent("Server", value: url.host() ?? url.absoluteString)
                        Link("Im Browser öffnen", destination: url)
                    } footer: {
                        Text("Benutzer, Passwort und ganze Etikettenbögen verwaltest du im Browser.")
                    }
                }
                Button("Abmelden", role: .destructive) { leaving = true }
                    .confirmationDialog("Von diesem Gerät abmelden?", isPresented: $leaving, titleVisibility: .visible) {
                        Button("Abmelden", role: .destructive) { Task { await session.signOut() } }
                    }
            }
            .navigationTitle("Mehr")
        }
    }
}
