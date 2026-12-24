import SwiftUI

/// Chooses places and items from lists and goes on to print their labels. Shown in a sheet.
struct LabelPicker: View {
    @Environment(Session.self) private var session
    @Environment(\.dismiss) private var dismiss

    private enum Source: Hashable { case newest, places, items, place(Int) }

    private struct Entry: Identifiable {
        let code: String
        let name: String
        var detail = ""
        var id: String { code }
    }

    @State private var source: Source
    @State private var items: [FoundItem]?
    /// In the order of choosing, which is the order on the sheet.
    @State private var chosen: [String] = []
    private let place: Int?

    /// With a place, everything in it starts out chosen.
    init(place: Int? = nil) {
        self.place = place
        _source = State(initialValue: place.map { .place($0) } ?? .newest)
    }

    private var tree: [TreeRow] { TreeRow.rows(session.places) }

    private func entry(_ found: FoundItem) -> Entry {
        Entry(code: found.item.code, name: found.item.name, detail: found.places.first.map { Format.path($0.path) } ?? "")
    }

    private func entry(_ row: TreeRow) -> Entry { Entry(code: row.place.code, name: row.path) }

    /// The items in a place and in the places inside it.
    private func contents(of place: Int) -> [Entry] {
        (items ?? []).filter { $0.places.contains { $0.path.contains { $0.id == place } } }.map(entry)
    }

    private var places: [Entry] {
        switch source {
        case .places: tree.map(entry)
        case .place(let id): TreeRow.rows(session.places, inside: id).map(entry)
        case .newest, .items: []
        }
    }

    private var goods: [Entry] {
        switch source {
        case .newest: (items ?? []).sorted { $0.id > $1.id }.prefix(30).map(entry)
        case .items: (items ?? []).map(entry)
        case .place(let id): contents(of: id)
        case .places: []
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Picker("Liste", selection: $source) {
                    Text("Zuletzt angelegt").tag(Source.newest)
                    Text("Alle Artikel").tag(Source.items)
                    Text("Alle Orte").tag(Source.places)
                    Section("Ort mit Inhalt") {
                        ForEach(tree) { Text($0.path).tag(Source.place($0.id)) }
                    }
                }
                .pickerStyle(.menu)
                section("Orte", places)
                section("Artikel", goods)
                if items != nil && places.isEmpty && goods.isEmpty {
                    Text("Hier gibt es noch nichts.").foregroundStyle(.secondary)
                }
            }
            .overlay { if items == nil { ProgressView() } }
            .navigationTitle(chosen.isEmpty ? "Etiketten" : "\(chosen.count) ausgewählt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    NavigationLink("Weiter") { LabelView(codes: chosen) { dismiss() } }.disabled(chosen.isEmpty || chosen.count > LabelView.most)
                }
            }
        }
        .task {
            // Loaded once, so that coming back from the preview keeps the choice.
            guard items == nil else { return }
            await session.attempt {
                items = try await session.get("/items")
                if let place { chosen = contents(of: place).map(\.code) }
            }
        }
    }

    @ViewBuilder
    private func section(_ title: String, _ entries: [Entry]) -> some View {
        if !entries.isEmpty {
            let all = entries.allSatisfy { chosen.contains($0.code) }
            Section {
                ForEach(entries) { entry in
                    CheckRow(title: entry.name, detail: entry.detail, on: chosen.contains(entry.code)) {
                        if chosen.contains(entry.code) { chosen.removeAll { $0 == entry.code } } else { chosen.append(entry.code) }
                    }
                }
            } header: {
                CheckHeader(title: title, all: all) {
                    let codes = entries.map(\.code)
                    chosen.removeAll(where: codes.contains)
                    if !all { chosen += codes }
                }
            }
        }
    }
}
