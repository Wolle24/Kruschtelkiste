import SwiftUI

struct PlacesView: View {
    @Environment(Session.self) private var session
    @State private var adding = false
    @State private var settings = false
    @State private var labels = false
    /// The places that are folded open, remembered on this device.
    @AppStorage("offeneOrte") private var stored = ""

    private var open: Set<Int> { Set(stored.split(separator: ",").compactMap { Int($0) }) }

    private func toggle(_ id: Int) {
        withAnimation { stored = open.symmetricDifference([id]).sorted().map(String.init).joined(separator: ",") }
    }

    /// The arrow in front of a place with more places in it.
    @ViewBuilder private func arrow(_ row: TreeRow) -> some View {
        let isOpen = open.contains(row.id)
        if row.hasChildren {
            Button { toggle(row.id) } label: {
                Image(systemName: "chevron.right")
                    .font(.footnote.bold())
                    .foregroundStyle(RowTint())
                    .rotationEffect(.degrees(isOpen ? 90 : 0))
                    .frame(width: 28, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Orte in \(row.place.name)")
            .accessibilityValue(isOpen ? "aufgeklappt" : "eingeklappt")
        } else if session.places.contains(where: { $0.parentId != nil }) {
            Color.clear.frame(width: 28, height: 1)
        }
    }

    var body: some View {
        Columns(empty: "Wähle links einen Ort", symbol: "archivebox") { selection in
            List(TreeRow.rows(session.places, open: open), selection: selection) { row in
                NavigationLink(value: Step(.place(row.id))) {
                    HStack(spacing: 4) {
                        arrow(row)
                        HStack(spacing: 12) {
                            Thumb(name: row.place.photo, symbol: row.depth == 0 ? "house" : "archivebox")
                            Text(row.place.name).font(row.depth == 0 ? .headline : .body)
                            Spacer()
                            if row.place.items > 0 {
                                Text("\(row.place.items)").foregroundStyle(.secondary).accessibilityLabel("\(row.place.items) Artikel")
                            }
                        }
                    }
                    .padding(.leading, CGFloat(min(row.depth, 5)) * 20)
                }
            }
            .columnStyle(selection)
            .overlay {
                if session.places.isEmpty {
                    ContentUnavailableView {
                        Label("Noch kein Ort", systemImage: "archivebox")
                    } description: {
                        Text("Lege zum Beispiel den Hobbyraum an.")
                    } actions: {
                        Button("Ort anlegen") { adding = true }.buttonStyle(.borderedProminent)
                    }
                }
            }
            .refreshable { await session.attempt(session.loadShared) }
            .navigationTitle("Orte")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Einstellungen", systemImage: "gearshape") { settings = true } }
                ToolbarItemGroup(placement: .primaryAction) {
                    Button("Etiketten drucken", systemImage: "printer") { labels = true }
                    Button("Ort anlegen", systemImage: "plus") { adding = true }
                }
            }
        }
        .sheet(isPresented: $adding) { PlaceForm(parent: nil) }
        .sheet(isPresented: $settings) { SettingsView() }
        .sheet(isPresented: $labels) { LabelPicker() }
    }
}

struct PlaceView: View {
    @Environment(Session.self) private var session
    @Environment(\.dismiss) private var dismiss
    @Environment(\.closeColumn) private var closeColumn
    let id: Int

    private enum Sheet: Identifiable {
        case item, place, inventory, labels, move([StoredItem]), tags([Item]), edit(Place)
        var id: String { String(describing: self) }
    }
    @State private var sheet: Sheet?
    @State private var page = UUID()

    var body: some View {
        Loaded { try await session.get("/locations/\(id)") as PlaceDetail } page: { content($0) }
            .sheet(item: $sheet) { sheet in
                switch sheet {
                case .item: ItemForm(place: id)
                case .place: PlaceForm(parent: id)
                case .inventory: InventoryView(id: id)
                case .labels: LabelPicker(place: id)
                case .move(let contents): MoveForm(from: id, contents: contents)
                case .tags(let items): TagsForm(items: items, all: true)
                case .edit(let place): PlaceForm(place: place)
                }
            }
    }

    private func content(_ detail: PlaceDetail) -> some View {
        List {
            HeroPhoto(name: detail.place.photo, height: 150)
            if detail.path.count > 1 || !detail.place.notes.isEmpty {
                Section {
                    if let parent = detail.path.dropLast().last {
                        NavigationLink(value: Step(route: .place(parent.id), page: page)) {
                            Label(Format.path(detail.path.dropLast()), systemImage: "mappin.and.ellipse")
                        }
                    }
                    if !detail.place.notes.isEmpty { Label(detail.place.notes, systemImage: "note.text") }
                }
            }
            if !detail.contents.isEmpty {
                Section("Inhalt") {
                    ForEach(detail.contents) { content in
                        HStack(alignment: .top, spacing: 12) {
                            Thumb(name: content.item.photo, symbol: "shippingbox")
                            VStack(alignment: .leading, spacing: 8) {
                                NavigationLink(value: Step(route: .item(content.id), page: page)) {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(content.item.name).font(.headline)
                                        TagLine(tags: content.item.tags)
                                        if content.item.low { LowBadge() }
                                    }
                                }
                                StockControl(item: content.item, place: id, qty: content.qty)
                            }
                        }
                    }
                }
            }
            if !detail.children.isEmpty {
                Section("Orte darin") {
                    ForEach(detail.children) { child in
                        NavigationLink(value: Step(route: .place(child.id), page: page)) {
                            HStack(spacing: 12) {
                                Thumb(name: child.photo, symbol: "archivebox")
                                Text(child.name)
                            }
                        }
                    }
                }
            }
        }
        .readableWidth()
        .scrollContentBackground(.hidden)
        .pageBackground()
        .overlay {
            if detail.contents.isEmpty && detail.children.isEmpty && detail.place.photo.isEmpty {
                ContentUnavailableView {
                    Label("Noch leer", systemImage: "archivebox")
                } actions: {
                    Button("Etwas hineinlegen") { sheet = .item }.buttonStyle(.borderedProminent)
                }
            }
        }
        .navigationTitle(detail.place.name)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Menu("Hinzufügen", systemImage: "plus") {
                    Button("Etwas hineinlegen", systemImage: "shippingbox") { sheet = .item }
                    Button("Ort darin anlegen", systemImage: "archivebox") { sheet = .place }
                }
                ActionsMenu(name: detail.place.name, code: detail.place.code, photo: detail.place.photo, url: "/locations/\(id)",
                            edit: { sheet = .edit(detail.place) }, leave: { if let closeColumn { closeColumn() } else { dismiss() } }) {
                    Button("Inventar", systemImage: "checklist") { sheet = .inventory }
                    if !detail.contents.isEmpty {
                        Button("Umlagern", systemImage: "arrow.right.arrow.left") { sheet = .move(detail.contents) }
                        Button("Schlagwörter ändern", systemImage: "tag") { sheet = .tags(detail.contents.map(\.item)) }
                    }
                    Button("Etiketten für den Inhalt", systemImage: "printer.dotmatrix") { sheet = .labels }
                }
            }
        }
    }
}

/// Moves several items at once out of a place. Shown in a sheet, every item starts out chosen.
private struct MoveForm: View {
    @Environment(Session.self) private var session
    let from: Int
    let contents: [StoredItem]
    @State private var chosen: Set<Int>
    @State private var to: Int?

    init(from: Int, contents: [StoredItem]) {
        self.from = from
        self.contents = contents
        _chosen = State(initialValue: Set(contents.map(\.id)))
    }

    private struct Move: Encodable { let items: [Int]; let to: Int }

    var body: some View {
        FormSheet(title: "Umlagern", canSave: to != nil && !chosen.isEmpty) {
            guard let to else { return nil }
            try await session.send("POST", "/locations/\(from)/move", Move(items: contents.map(\.id).filter(chosen.contains), to: to))
            return nil
        } fields: {
            Section { ScannedPlacePicker(title: "Neuer Ort", selection: $to) }
            Section {
                ForEach(contents) { content in
                    CheckRow(title: content.item.name, detail: Format.amount(content.qty, of: content.item), on: chosen.contains(content.id)) {
                        chosen.formSymmetricDifference([content.id])
                    }
                }
            } header: {
                CheckHeader(title: "\(chosen.count) von \(contents.count) Artikeln", all: chosen.count == contents.count) {
                    chosen = chosen.count == contents.count ? [] : Set(contents.map(\.id))
                }
            }
        }
    }
}

/// Label, photo, editing and deleting are the same for places and items.
struct ActionsMenu<Extra: View>: View {
    @Environment(Session.self) private var session
    let name: String
    let code: String
    let photo: String
    let url: String
    let edit: () -> Void
    let leave: () -> Void
    @ViewBuilder let extra: Extra

    @State private var printing = false
    @State private var deleting = false
    @State private var source: PhotoSource?

    var body: some View {
        Menu("Aktionen", systemImage: "ellipsis") {
            extra
            Button("Etikett drucken", systemImage: "printer") { printing = true }
            Section {
                PhotoButtons(source: $source)
                if !photo.isEmpty {
                    Button("Foto löschen", systemImage: "trash", role: .destructive) { save(nil) }
                }
            }
            Section("Kurzcode \(code)") {
                Button("Bearbeiten", systemImage: "pencil", action: edit)
                Button("Löschen", systemImage: "trash", role: .destructive) { deleting = true }
            }
        }
        .sheet(isPresented: $printing) { NavigationStack { LabelView(code: code, name: name) } }
        .photoSource($source, picked: save)
        .confirmationDialog("„\(name)“ löschen?", isPresented: $deleting, titleVisibility: .visible) {
            Button("Löschen", role: .destructive) {
                // Leaves first: the page would otherwise try to load what is gone.
                leave()
                Task { await session.attempt { try await session.send("DELETE", url) } }
            }
        }
    }

    private func save(_ image: UIImage?) {
        Task { await session.attempt { try await session.setPhoto(image, at: url) } }
    }
}

struct PlaceForm: View {
    @Environment(Session.self) private var session
    private let id: Int?
    @State private var input: PlaceInput
    @State private var photo: UIImage?
    @State private var source: PhotoSource?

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
            let path = "/locations/\(try await session.create("/locations", input))"
            // The place is saved by now, so a failed photo must not keep the form open for a second try.
            if let photo { await session.attempt { try await session.setPhoto(photo, at: path) } }
            return path
        } fields: {
            Section {
                TextField("Name, z. B. Box 1", text: $input.name)
                if id == nil { NewPhotoRows(source: $source, photo: photo) }
            }
            Section {
                PlacePicker(title: "Liegt in", empty: "Ganz oben", without: id, selection: $input.parentId)
                TextField("Notiz", text: $input.notes, axis: .vertical).lineLimit(2...6)
            }
        }
        .photoSource($source) { photo = $0 }
    }
}

/// Counting what is in a place. Shown in a sheet, because it is saved or dropped as a whole.
struct InventoryView: View {
    @Environment(Session.self) private var session
    @Environment(\.dismiss) private var dismiss
    @Environment(\.closeColumn) private var closeColumn
    let id: Int

    private struct Row: Identifiable {
        let item: Item
        let before: Double
        var text: String
        var checked: Bool
        var id: Int { item.id }
        var qty: Double? { Format.parse(text) }
    }

    @State private var rows: [Row]?
    @State private var query = ""
    @State private var found: [FoundItem] = []
    @State private var confirming = false
    @State private var busy = false

    private var open: Int { rows?.filter { !$0.checked }.count ?? 0 }
    private var valid: Bool { rows?.allSatisfy { $0.qty != nil } ?? false }

    var body: some View {
        NavigationStack { list }
            .interactiveDismissDisabled(rows?.contains(where: \.checked) ?? false)
    }

    private var list: some View {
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
        .navigationTitle("Inventar")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Speichern") { if open > 0 { confirming = true } else { save() } }
                    .disabled(busy || !valid || rows?.allSatisfy { !$0.checked } ?? true)
                    .confirmationDialog("\(open) Artikel sind noch nicht geprüft.", isPresented: $confirming, titleVisibility: .visible) {
                        Button("Trotzdem speichern") { save() }
                    }
            }
        }
        .task {
            // Loaded once only, so a change elsewhere does not wipe out what was counted.
            guard rows == nil else { return }
            await session.attempt {
                let detail: PlaceDetail = try await session.get("/locations/\(id)")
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
                HStack(spacing: 12) {
                    Image(systemName: row.wrappedValue.checked ? "checkmark.circle.fill" : "circle").font(.title2)
                    Text(item.name).foregroundStyle(Color.primary).multilineTextAlignment(.leading)
                }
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
