import SwiftUI

struct ItemView: View {
    @Environment(Session.self) private var session
    @Environment(\.dismiss) private var dismiss
    @Environment(\.closeColumn) private var closeColumn
    let id: Int

    private enum Sheet: Identifiable {
        case add(Item), move(Item, Spot), edit(Item)
        var id: String {
            switch self {
            case .add: "add"
            case .move(_, let spot): "move \(spot.id)"
            case .edit: "edit"
            }
        }
    }
    @State private var sheet: Sheet?
    @State private var page = UUID()

    var body: some View {
        Loaded { try await session.get("/items/\(id)") as ItemDetail } page: { content($0) }
            .sheet(item: $sheet) { sheet in
                switch sheet {
                case .add(let item): StoreForm(item: item, from: nil)
                case .move(let item, let spot): StoreForm(item: item, from: spot)
                case .edit(let item): ItemForm(item: item)
                }
            }
    }

    private func content(_ detail: ItemDetail) -> some View {
        let item = detail.item
        return List {
            HeroPhoto(name: item.photo)
            if item.unnamed == true {
                Section { Button("Benennen", systemImage: "pencil") { sheet = .edit(item) } }
            }
            Section {
                LabeledContent("Insgesamt") { Text(Format.amount(item.total, of: item)).bold() }
                if let min = item.minQty {
                    LabeledContent("Nachbestellen ab") {
                        HStack {
                            if item.low { LowBadge() }
                            Text(Format.amount(min, of: item))
                        }
                    }
                }
                if !item.tags.isEmpty { Label(item.tags.joined(separator: ", "), systemImage: "tag") }
                if !item.notes.isEmpty { Label(item.notes, systemImage: "note.text") }
                if let codes = item.barcodes, !codes.isEmpty { Label(codes.joined(separator: ", "), systemImage: "barcode") }
            }
            Section("Hier liegt es") {
                ForEach(detail.places) { spot in
                    VStack(alignment: .leading, spacing: 8) {
                        NavigationLink(value: Step(route: .place(spot.id), page: page)) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(spot.path.last?.name ?? "").font(.headline)
                                if spot.path.count > 1 {
                                    Text(Format.path(spot.path.dropLast())).font(.subheadline).foregroundStyle(.secondary)
                                }
                            }
                        }
                        StockControl(item: item, place: spot.id, qty: spot.qty)
                    }
                    .swipeActions {
                        Button("Umlagern", systemImage: "arrow.right.arrow.left") { sheet = .move(item, spot) }.tint(.indigo)
                    }
                }
                if detail.places.count == 1, let spot = detail.places.first {
                    Button("Umlagern", systemImage: "arrow.right.arrow.left") { sheet = .move(item, spot) }
                } else if !detail.places.isEmpty {
                    Menu {
                        ForEach(detail.places) { spot in Button("Aus \(Format.path(spot.path))") { sheet = .move(item, spot) } }
                    } label: {
                        Label("Umlagern", systemImage: "arrow.right.arrow.left")
                    }
                }
                Button("An einem Ort einlagern", systemImage: "plus") { sheet = .add(item) }
            }
            if !detail.movements.isEmpty {
                Section("Verlauf") {
                    ForEach(Array(detail.movements.enumerated()), id: \.element.id) { n, m in
                        HStack {
                            VStack(alignment: .leading) {
                                Text("\(Format.kind(m)) · \(Format.change(m, of: item))").strikethrough(m.undone)
                                Text("\(m.at.formatted(date: .numeric, time: .shortened)) · \(m.user) · \(m.location?.name ?? "gelöschter Ort")")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if n < 5 && m.canUndo {
                                Button("Rückgängig", systemImage: "arrow.uturn.backward") {
                                    Task { await session.attempt { try await session.send("POST", "/movements/\(m.id)/undo") } }
                                }
                                .labelStyle(.iconOnly).buttonStyle(.borderless)
                            }
                        }
                    }
                }
            }
        }
        .readableWidth()
        .scrollContentBackground(.hidden)
        .pageBackground()
        .navigationTitle(item.name)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                ActionsMenu(name: item.name, code: item.code, photo: item.photo, url: "/items/\(id)",
                            edit: { sheet = .edit(item) }, leave: { if let closeColumn { closeColumn() } else { dismiss() } }) {}
            }
        }
    }
}

/// Puts an item into a place, either from outside or out of another place.
private struct StoreForm: View {
    @Environment(Session.self) private var session
    let item: Item
    let from: Spot?
    @State private var place: Int?
    @State private var text = "1"
    @State private var level = 2

    private struct Delta: Encodable { let locationId: Int; let delta: Double }
    private struct Total: Encodable { let locationId: Int; let qty: Double }
    private struct Move: Encodable { let from: Int; let to: Int; let qty: Double }

    var body: some View {
        FormSheet(title: from == nil ? "Einlagern" : "Umlagern", canSave: place != nil) {
            guard let place else { return nil }
            guard let qty = item.counting == .rough ? Double(level) : Format.parse(text) else {
                throw Failure(text: "Die Menge ist keine Zahl.")
            }
            if let from {
                try await session.send("POST", "/items/\(item.id)/move", Move(from: from.id, to: place, qty: qty))
            } else if item.counting == .rough {
                try await session.send("POST", "/items/\(item.id)/stock", Total(locationId: place, qty: qty))
            } else {
                try await session.send("POST", "/items/\(item.id)/stock", Delta(locationId: place, delta: qty))
            }
            return nil
        } fields: {
            if let from { LabeledContent("Aus", value: Format.path(from.path)) }
            PlacePicker(title: from == nil ? "Ort" : "Neuer Ort", selection: $place)
            if item.counting == .exact {
                AmountField(title: "Menge", text: $text)
            } else if from == nil {
                LevelPicker(level: $level)
            }
        }
    }
}

/// A quantity to type in, with plus and minus for single steps.
private struct AmountField: View {
    let title: String
    @Binding var text: String

    private var qty: Double { Format.parse(text) ?? 0 }

    var body: some View {
        // Not LabeledContent: it would have the name read out twice for each control.
        HStack(spacing: 12) {
            Text(title).layoutPriority(1).accessibilityHidden(true)
            TextField(title, text: $text).keyboardType(.decimalPad).multilineTextAlignment(.trailing).monospacedDigit()
            Stepper(title, onIncrement: { step(1) }, onDecrement: qty > 0 ? { step(-1) } : nil).labelsHidden()
        }
        .sensoryFeedback(.selection, trigger: qty)
    }

    private func step(_ change: Double) {
        text = Format.editable(max(0, qty + change))
    }
}

private struct LevelPicker: View {
    @Binding var level: Int

    var body: some View {
        Picker("Füllstand", selection: $level) {
            Text("voll").tag(2)
            Text("wenig").tag(1)
        }
    }
}

struct ItemForm: View {
    @Environment(Session.self) private var session
    @Environment(\.dismiss) private var dismiss
    private let item: Item?
    @State private var input: ItemInput
    @State private var tags: String
    @State private var barcodes: String
    @State private var remind: Bool
    @State private var min: String
    @State private var qty = "1"
    @State private var level = 2
    @State private var photo: UIImage?
    @State private var source: PhotoSource?
    @State private var similar: [FoundItem] = []

    init(place: Int?) {
        item = nil
        _input = State(initialValue: ItemInput(locationId: place))
        _tags = State(initialValue: "")
        _barcodes = State(initialValue: "")
        _remind = State(initialValue: false)
        _min = State(initialValue: "1")
    }

    init(item: Item) {
        self.item = item
        _input = State(initialValue: ItemInput(name: item.unnamed == true ? "" : item.name, notes: item.notes, unit: item.unit, counting: item.counting))
        _tags = State(initialValue: item.tags.joined(separator: ", "))
        _barcodes = State(initialValue: item.barcodes?.joined(separator: ", ") ?? "")
        _remind = State(initialValue: item.minQty != nil)
        _min = State(initialValue: Format.editable(item.minQty ?? 1))
    }

    var body: some View {
        FormSheet(title: item == nil ? "Artikel anlegen" : item?.unnamed == true ? "Artikel benennen" : "Artikel bearbeiten", canSave: !input.name.isEmpty, printable: item == nil, save: save) {
            if let item, item.unnamed == true { HeroPhoto(name: item.photo) }
            Section {
                TextField("Name, z. B. Bremsbeläge", text: $input.name)
                if item == nil {
                    PhotoButtons(source: $source)
                    if let photo {
                        Image(uiImage: photo).resizable().scaledToFit().frame(maxHeight: 160).accessibilityLabel("Gewähltes Foto")
                    }
                }
            }
            if !similar.isEmpty {
                Section("Gibt es schon. Meinst du einen davon?") {
                    ForEach(similar) { hit in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(hit.item.name)
                                Text(hit.places.first.map { Format.path($0.path) } ?? "Liegt gerade nirgends")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if input.locationId != nil {
                                Button("Einlagern") { store(hit) }.buttonStyle(.bordered)
                            }
                        }
                    }
                }
            }
            if item == nil {
                Section {
                    PlacePicker(title: "Ort", empty: "Noch keiner", selection: $input.locationId)
                    if input.locationId != nil {
                        if input.counting == .exact {
                            AmountField(title: "Menge", text: $qty)
                        } else {
                            LevelPicker(level: $level)
                        }
                    }
                }
            }
            Section {
                Toggle("Erinnern, wenn es knapp wird", isOn: $remind)
                if remind && input.counting == .exact {
                    AmountField(title: "Nachbestellen ab", text: $min)
                }
                Toggle("Nur grob zählen", isOn: Binding { input.counting == .rough } set: { input.counting = $0 ? .rough : .exact })
                if input.counting == .exact {
                    LabeledContent("Einheit") { TextField("Einheit", text: $input.unit).multilineTextAlignment(.trailing) }
                }
            } footer: {
                if let item, item.counting != input.counting {
                    Text("Eine andere Zählweise setzt die Mengen zurück.")
                } else {
                    Text("Grob heißt: voll, wenig oder leer.")
                }
            }
            Section {
                TagField(title: "Schlagwörter, mit Komma getrennt", text: $tags)
                TextField("Barcode", text: $barcodes).keyboardType(.numbersAndPunctuation).autocorrectionDisabled()
                TextField("Notiz", text: $input.notes, axis: .vertical).lineLimit(2...6)
            }
        }
        .photoSource($source) { photo = $0 }
        .task(id: input.name) {
            // Offers items that already exist, so the same thing is not entered twice.
            let query = input.name.trimmingCharacters(in: .whitespaces)
            guard item == nil, query.count >= 3 else { similar = []; return }
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            if let all: [FoundItem] = try? await session.get("/items", query: ["q": query]) { similar = Array(all.prefix(5)) }
        }
    }

    private func save() async throws -> String? {
        var input = input
        input.tags = Format.tags(tags)
        input.barcodes = Format.tags(barcodes)
        if remind {
            guard let value = input.counting == .rough ? 1 : Format.parse(min) else { throw Failure(text: "Der Mindestbestand ist keine Zahl.") }
            input.minQty = value
        }
        if let item {
            try await session.send("PUT", "/items/\(item.id)", input)
            return nil
        }
        if input.locationId != nil {
            guard let value = input.counting == .rough ? Double(level) : Format.parse(qty) else { throw Failure(text: "Die Menge ist keine Zahl.") }
            input.qty = value
        }
        let id = try await session.create("/items", input)
        // The item is saved by now, so a failed photo must not keep the form open for a second try.
        if let photo { await session.attempt { try await session.setPhoto(photo, at: "/items/\(id)") } }
        return "/items/\(id)"
    }

    private func store(_ hit: FoundItem) {
        guard let place = input.locationId else { return }
        struct Total: Encodable { let locationId: Int; let qty: Double }
        let there = hit.places.first { $0.id == place }?.qty ?? 0
        let count = input.counting == .exact ? Format.parse(qty) : 1
        let total = hit.item.counting == .rough ? 2 : there + (count ?? 1)
        Task {
            if (try? await session.send("POST", "/items/\(hit.id)/stock", Total(locationId: place, qty: total))) != nil { dismiss() }
        }
    }
}
