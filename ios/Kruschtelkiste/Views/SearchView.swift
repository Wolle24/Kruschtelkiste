import SwiftUI

struct SearchView: View {
    @Environment(Session.self) private var session
    @State private var query = ""
    @State private var items: [FoundItem]?
    @State private var tags: [Tag] = []
    @State private var chosen: [String] = []
    /// Leaves out what is used up.
    @State private var stocked = false
    @State private var adding = false
    @State private var naming = false
    @State private var tagging = false

    private var places: [TreeRow] {
        let words = query.lowercased().split(separator: " ")
        // Places have no tags.
        guard !words.isEmpty, chosen.isEmpty else { return [] }
        return TreeRow.rows(session.places).filter { row in
            words.allSatisfy { (row.place.name + " " + row.place.code).lowercased().contains($0) }
        }
    }

    private struct Search: Equatable { let query: String; let tags: [String]; let stocked: Bool; let revision: Int }

    /// The chosen tags stay in front, so that they can always be switched off again.
    private var chips: [String] {
        chosen + tags.map(\.name).filter { name in !chosen.contains { $0.caseInsensitiveCompare(name) == .orderedSame } }
    }

    private var tagBar: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                Toggle("Vorrätig", systemImage: "checkmark.circle", isOn: $stocked)
                ForEach(chips, id: \.self) { name in
                    Toggle(name, isOn: Binding { chosen.contains(name) } set: { on in
                        if on { chosen.append(name) } else { chosen.removeAll { $0 == name } }
                    })
                }
            }
            .toggleStyle(.button)
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }

    var body: some View {
        Columns(empty: "Wähle links einen Artikel", symbol: "shippingbox") { selection in
            List(selection: selection) {
                if !chips.isEmpty || stocked {
                    Section { tagBar }
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }
                if session.unnamed > 0 && query.isEmpty {
                    Section { Button("\(session.unnamed) noch zu benennen", systemImage: "pencil") { naming = true } }
                }
                if !places.isEmpty {
                    Section("Orte") {
                        ForEach(places) { row in
                            NavigationLink(value: Step(.place(row.id))) {
                                HStack(spacing: 12) {
                                    Thumb(name: row.place.photo, symbol: "archivebox")
                                    Text(row.path)
                                }
                            }
                        }
                    }
                }
                if let items, !items.isEmpty {
                    Section("Artikel") {
                        ForEach(items) { found in
                            NavigationLink(value: Step(.item(found.id))) { ItemRow(found: found) }
                        }
                    }
                }
            }
            .columnStyle(selection)
            .overlay {
                if items == nil {
                    ProgressView()
                } else if items?.isEmpty == true && places.isEmpty {
                    if !chosen.isEmpty || stocked {
                        ContentUnavailableView("Kein Artikel gefunden", systemImage: "tag")
                    } else if query.isEmpty {
                        ContentUnavailableView("Noch ist alles leer", systemImage: "archivebox",
                                               description: Text("Lege zuerst unter „Orte“ einen Ort an."))
                    } else {
                        ContentUnavailableView.search(text: query)
                    }
                }
            }
            // The keyboard would cover the last rows.
            .scrollDismissesKeyboard(.immediately)
            .searchable(text: $query, prompt: "Name, Schlagwort oder Kurzcode")
            .navigationTitle("Suche")
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    if items?.isEmpty == false { Button("Schlagwörter ändern", systemImage: "tag") { tagging = true } }
                    Button("Artikel anlegen", systemImage: "plus") { adding = true }
                }
            }
        }
        .task(id: Search(query: query, tags: chosen, stocked: stocked, revision: session.revision)) {
            // Waits for a pause in typing; a new letter cancels this task.
            if items != nil { try? await Task.sleep(for: .milliseconds(200)) }
            guard !Task.isCancelled else { return }
            let filter = chosen.joined(separator: ",")
            await session.attempt { items = try await session.get("/items", query: ["q": query, "tags": filter, "stocked": stocked ? "1" : ""]) }
            // An older server does not know this address; then there is no filter.
            if let found: [Tag] = try? await session.get("/tags", query: ["tags": filter]) { tags = found }
        }
        .sheet(isPresented: $adding) { ItemForm(place: nil) }
        .sheet(isPresented: $naming) { NamingView() }
        .sheet(isPresented: $tagging) { TagsForm(items: items?.map(\.item) ?? [], all: false) }
    }
}

struct ReorderView: View {
    @Environment(Session.self) private var session

    var body: some View {
        Columns(empty: "Wähle links einen Artikel", symbol: "shippingbox") { selection in
            Loaded { try await session.get("/reorder") as [FoundItem] } page: { items in
                List(items, selection: selection) { found in
                    NavigationLink(value: Step(.item(found.id))) {
                        HStack(spacing: 12) {
                            Thumb(name: found.item.photo, symbol: "shippingbox")
                            VStack(alignment: .leading, spacing: 2) {
                                Text(found.item.name).font(.headline)
                                Text("Noch \(Format.amount(found.item.total, of: found.item))").font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .columnStyle(selection)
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
        }
    }
}

struct SettingsView: View {
    @Environment(Session.self) private var session
    @Environment(\.dismiss) private var dismiss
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
            .navigationTitle("Einstellungen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Fertig") { dismiss() } }
        }
    }
}
