import SwiftUI

struct PlacesView: View {
    @Environment(Session.self) private var session
    @State private var adding = false

    var body: some View {
        NavigationStack {
            List(TreeRow.rows(session.places)) { row in
                NavigationLink(value: Route.place(row.id)) {
                    HStack {
                        Text(row.place.name).padding(.leading, CGFloat(min(row.depth, 6)) * 18)
                        Spacer()
                        if row.place.items > 0 {
                            Text("\(row.place.items)").foregroundStyle(.secondary).accessibilityLabel("\(row.place.items) Artikel")
                        }
                    }
                }
            }
            .overlay {
                if session.places.isEmpty {
                    ContentUnavailableView("Noch kein Ort", systemImage: "archivebox",
                                           description: Text("Lege zum Beispiel den Hobbyraum an."))
                }
            }
            .refreshable { await session.attempt(session.loadPlaces) }
            .navigationTitle("Orte")
            .toolbar { Button("Ort anlegen", systemImage: "plus") { adding = true } }
            .routes()
        }
        .sheet(isPresented: $adding) { PlaceForm(parent: nil) }
    }
}

struct PlaceView: View {
    @Environment(Session.self) private var session
    let id: Int

    private enum Sheet: Identifiable {
        case item, place, edit(Place)
        var id: String { String(describing: self) }
    }
    @State private var sheet: Sheet?

    var body: some View {
        Loaded { try await session.get("/locations/\(id)") as PlaceDetail } page: { page($0) }
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $sheet) { sheet in
                switch sheet {
                case .item: ItemForm(place: id)
                case .place: PlaceForm(parent: id)
                case .edit(let place): PlaceForm(place: place)
                }
            }
    }

    private func page(_ detail: PlaceDetail) -> some View {
        List {
            if detail.path.count > 1 {
                Text(Format.path(detail.path.dropLast())).font(.subheadline).foregroundStyle(.secondary)
            }
            Section("Inhalt") {
                if detail.contents.isEmpty { Text("Hier liegt direkt nichts.").foregroundStyle(.secondary) }
                ForEach(detail.contents) { content in
                    HStack(spacing: 12) {
                        NavigationLink(value: Route.item(content.id)) {
                            HStack(spacing: 12) {
                                Thumb(name: content.item.photo)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(content.item.name)
                                    if content.item.low { LowBadge() }
                                }
                            }
                        }
                        StockControl(item: content.item, place: id, qty: content.qty)
                    }
                }
                Button("Etwas hineinlegen", systemImage: "plus") { sheet = .item }
                NavigationLink(value: Route.inventory(id)) { Label("Inventar", systemImage: "checklist") }
            }
            Section("Orte darin") {
                ForEach(detail.children) { child in
                    NavigationLink(value: Route.place(child.id)) {
                        HStack(spacing: 12) {
                            Thumb(name: child.photo)
                            Text(child.name)
                        }
                    }
                }
                Button("Ort darin anlegen", systemImage: "plus") { sheet = .place }
            }
            AboutSection(name: detail.place.name, code: detail.place.code, photo: detail.place.photo,
                         notes: detail.place.notes, url: "/locations/\(id)") { sheet = .edit(detail.place) }
        }
        .navigationTitle(detail.place.name)
    }
}

/// Notes, photo, label, editing and deleting are the same for places and items.
struct AboutSection: View {
    @Environment(Session.self) private var session
    @Environment(\.dismiss) private var dismiss
    let name: String
    let code: String
    let photo: String
    let notes: String
    let url: String
    let edit: () -> Void
    @State private var deleting = false

    var body: some View {
        Section("Details") {
            if !notes.isEmpty { Text(notes) }
            PhotoEditor(photo: photo, url: url)
            NavigationLink(value: Route.label(code: code, name: name)) {
                LabeledContent { Text(code).monospaced() } label: { Label("Etikett drucken", systemImage: "printer") }
            }
            Button("Bearbeiten", systemImage: "pencil", action: edit)
            Button("Löschen", systemImage: "trash", role: .destructive) { deleting = true }
                .foregroundStyle(.red)
                .confirmationDialog("„\(name)“ löschen?", isPresented: $deleting, titleVisibility: .visible) {
                    Button("Löschen", role: .destructive) {
                        Task {
                            await session.attempt {
                                // Leave first: this page would otherwise try to load what is gone.
                                try await session.send("DELETE", url)
                                dismiss()
                            }
                        }
                    }
                }
        }
    }
}

struct PlaceForm: View {
    @Environment(Session.self) private var session
    private let id: Int?
    @State private var input: PlaceInput

    init(parent: Int?) {
        id = nil
        _input = State(initialValue: PlaceInput(parentId: parent))
    }

    init(place: Place) {
        id = place.id
        _input = State(initialValue: PlaceInput(parentId: place.parentId, name: place.name, notes: place.notes))
    }

    var body: some View {
        FormSheet(title: id == nil ? "Ort anlegen" : "Ort bearbeiten", canSave: !input.name.isEmpty, printable: id == nil) {
            if let id {
                try await session.send("PUT", "/locations/\(id)", input)
                return nil
            }
            return "/locations/\(try await session.create("/locations", input))"
        } fields: {
            TextField("Name", text: $input.name, prompt: Text("z. B. Box 1"))
            PlacePicker(title: "Liegt in", empty: "Ganz oben", without: id, selection: $input.parentId)
            TextField("Notiz", text: $input.notes, axis: .vertical).lineLimit(2...6)
        }
    }
}

struct InventoryView: View {
    @Environment(Session.self) private var session
    @Environment(\.dismiss) private var dismiss
    let id: Int

    private struct Row: Identifiable {
        let item: Item
        let before: Double
        var text: String
        var checked: Bool
        var id: Int { item.id }
        var qty: Double? { Format.parse(text) }
    }

    @State private var title = "Inventar"
    @State private var rows: [Row]?
    @State private var query = ""
    @State private var found: [FoundItem] = []
    @State private var confirming = false
    @State private var busy = false

    private var open: Int { rows?.filter { !$0.checked }.count ?? 0 }
    private var valid: Bool { rows?.allSatisfy { $0.qty != nil } ?? false }

    var body: some View {
        List {
            Section {
                if rows?.isEmpty == true { Text("Laut Liste ist hier nichts. Füge hinzu, was du findest.").foregroundStyle(.secondary) }
                ForEach(Binding { rows ?? [] } set: { rows = $0 }) { $row in line($row) }
            } header: {
                Text("Hake ab, was stimmt, oder trage die richtige Menge ein. Was fehlt, setzt du auf 0.").textCase(nil)
            }
            Section("Liegt noch etwas drin?") {
                TextField("Artikel suchen", text: $query).autocorrectionDisabled()
                ForEach(found) { hit in
                    Button(hit.item.name, systemImage: "plus") {
                        rows?.append(Row(item: hit.item, before: 0, text: hit.item.counting == .rough ? "2" : "1", checked: true))
                        query = ""
                    }
                }
            }
            let changes = rows?.filter { $0.qty != $0.before } ?? []
            if !changes.isEmpty {
                Section("Abweichungen") {
                    ForEach(changes) { row in
                        LabeledContent(row.item.name) {
                            Text("\(Format.amount(row.before, of: row.item)) → \(row.qty.map { Format.amount($0, of: row.item) } ?? "?")")
                        }
                    }
                }
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button("Speichern") { if open > 0 { confirming = true } else { save() } }
                .disabled(busy || !valid || rows?.allSatisfy { !$0.checked } ?? true)
                .confirmationDialog("\(open) Artikel sind noch nicht geprüft.", isPresented: $confirming, titleVisibility: .visible) {
                    Button("Trotzdem speichern") { save() }
                }
        }
        .task {
            // Loaded once only, so a change elsewhere does not wipe out what was counted.
            guard rows == nil else { return }
            await session.attempt {
                let detail: PlaceDetail = try await session.get("/locations/\(id)")
                title = "Inventar: \(detail.place.name)"
                rows = detail.contents.map { Row(item: $0.item, before: $0.qty, text: Format.editable($0.qty), checked: false) }
            }
        }
        .task(id: query) {
            guard !query.trimmingCharacters(in: .whitespaces).isEmpty else { found = []; return }
            try? await Task.sleep(for: .milliseconds(200))
            guard !Task.isCancelled else { return }
            await session.attempt {
                let all: [FoundItem] = try await session.get("/items", query: ["q": query])
                found = Array(all.filter { hit in !(rows ?? []).contains { $0.id == hit.id } }.prefix(6))
            }
        }
    }

    private func line(_ row: Binding<Row>) -> some View {
        let item = row.wrappedValue.item
        // Entering a quantity counts as checking it.
        let text = Binding { row.wrappedValue.text } set: { new in
            guard new != row.wrappedValue.text else { return }
            row.wrappedValue.text = new
            row.wrappedValue.checked = true
        }
        return HStack {
            Button {
                row.wrappedValue.checked.toggle()
            } label: {
                Label(item.name, systemImage: row.wrappedValue.checked ? "checkmark.circle.fill" : "circle").foregroundStyle(.primary)
            }
            .accessibilityAddTraits(row.wrappedValue.checked ? .isSelected : [])
            Spacer()
            if item.counting == .rough {
                Picker("Füllstand von \(item.name)", selection: text) {
                    ForEach(Format.levels.indices, id: \.self) { Text(Format.levels[$0]).tag(String($0)) }
                }
                .labelsHidden()
            } else {
                TextField("Menge", text: text)
                    .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                    .textFieldStyle(.roundedBorder).frame(width: 80)
                    .accessibilityLabel("Menge von \(item.name)")
                Text(item.unit).foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.borderless)
    }

    private func save() {
        struct Body: Encodable { let counts: [Count] }
        // Only what was counted is sent, so a booking made meanwhile elsewhere stays untouched.
        let counts = (rows ?? []).filter(\.checked).compactMap { row in row.qty.map { Count(itemId: row.id, qty: $0) } }
        busy = true
        Task {
            await session.attempt {
                try await session.send("POST", "/locations/\(id)/inventory", Body(counts: counts))
                dismiss()
            }
            busy = false
        }
    }
}
