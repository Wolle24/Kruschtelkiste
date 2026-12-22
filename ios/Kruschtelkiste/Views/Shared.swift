import SwiftUI

/// Loads a value when the page appears and again after every change.
struct Loaded<Value, Page: View>: View {
    @Environment(Session.self) private var session
    let load: () async throws -> Value
    @ViewBuilder let page: (Value) -> Page

    @State private var value: Value?
    @State private var problem: String?

    var body: some View {
        Group {
            if let value {
                page(value).refreshable { await reload() }
            } else if let problem {
                ContentUnavailableView {
                    Label("Nicht geladen", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(problem)
                } actions: {
                    Button("Noch einmal versuchen") { Task { await reload() } }
                }
            } else {
                ProgressView()
            }
        }
        .task(id: session.revision) { await reload() }
    }

    private func reload() async {
        do {
            value = try await load()
            problem = nil
        } catch is CancellationError {
        } catch {
            if value == nil { problem = error.localizedDescription } else { session.problem = error.localizedDescription }
        }
    }
}

struct Photo: View {
    @Environment(Session.self) private var session
    let name: String
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Rectangle().fill(.quaternary)
            if let image { Image(uiImage: image).resizable().scaledToFill() }
        }
        .task(id: name) { image = await session.photo(name) }
        .accessibilityHidden(true)
    }
}

struct Thumb: View {
    let name: String

    var body: some View {
        if !name.isEmpty {
            Photo(name: name).frame(width: 44, height: 44).clipShape(.rect(cornerRadius: 8))
        }
    }
}

struct LowBadge: View {
    var body: some View {
        Text("nachbestellen")
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8).padding(.vertical, 2)
            .foregroundStyle(.orange)
            .background(.orange.opacity(0.15), in: .capsule)
    }
}

struct ItemRow: View {
    let found: FoundItem

    var body: some View {
        HStack(spacing: 12) {
            Thumb(name: found.item.photo)
            VStack(alignment: .leading, spacing: 2) {
                Text(found.item.name).font(.headline)
                if found.places.isEmpty {
                    Text("Liegt gerade nirgends").font(.subheadline).foregroundStyle(.secondary)
                }
                ForEach(found.places) { spot in
                    Text("\(Format.path(spot.path)): \(Format.amount(spot.qty, of: found.item))")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                if found.item.low { LowBadge() }
            }
        }
    }
}

/// Minus, quantity and plus for one item in one place. Tapping the quantity overwrites it.
struct StockControl: View {
    @Environment(Session.self) private var session
    let item: Item
    let place: Int
    let qty: Double

    @State private var busy = false
    @State private var editing = false
    @State private var text = ""

    private struct Delta: Encodable { let locationId: Int; let delta: Double }
    private struct Total: Encodable { let locationId: Int; let qty: Double }

    var body: some View {
        Group {
            if item.counting == .rough {
                Menu(Format.amount(qty, of: item)) {
                    ForEach(Format.levels.indices, id: \.self) { level in
                        Button(Format.levels[level]) { send(Total(locationId: place, qty: Double(level))) }
                    }
                }
                .accessibilityLabel("Füllstand von \(item.name): \(Format.amount(qty, of: item))")
            } else {
                HStack(spacing: 4) {
                    button("minus", "\(item.name): eins entnehmen") { send(Delta(locationId: place, delta: -min(1, qty))) }
                        .disabled(qty <= 0)
                    Button(Format.amount(qty, of: item)) {
                        text = Format.editable(qty)
                        editing = true
                    }
                    .foregroundStyle(.primary)
                    .accessibilityHint("Menge ändern")
                    button("plus", "\(item.name): eins dazulegen") { send(Delta(locationId: place, delta: 1)) }
                }
            }
        }
        .buttonStyle(.borderless)
        .disabled(busy)
        .sensoryFeedback(.success, trigger: qty)
        .alert("Menge von \(item.name)", isPresented: $editing) {
            TextField("Menge", text: $text).keyboardType(.decimalPad)
            Button("Abbrechen", role: .cancel) {}
            Button("Speichern") {
                if let value = Format.parse(text) {
                    send(Total(locationId: place, qty: value))
                } else {
                    session.problem = "„\(text)“ ist keine Menge."
                }
            }
        }
    }

    private func button(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).frame(width: 40, height: 40).background(.quaternary, in: .circle)
        }
        .accessibilityLabel(label)
    }

    private func send(_ body: some Encodable) {
        busy = true
        Task {
            await session.attempt { try await session.send("POST", "/items/\(item.id)/stock", body) }
            busy = false
        }
    }
}

struct PlacePicker: View {
    @Environment(Session.self) private var session
    let title: String
    var empty = "Bitte wählen"
    var without: Int?
    @Binding var selection: Int?

    var body: some View {
        Picker(title, selection: $selection) {
            Text(empty).tag(Int?.none)
            ForEach(TreeRow.rows(session.places, without: without)) { Text($0.path).tag(Int?.some($0.id)) }
        }
        .pickerStyle(.navigationLink)
    }
}

/// Adds the pages that every tab can open.
extension View {
    func routes() -> some View {
        navigationDestination(for: Route.self) { route in
            switch route {
            case .place(let id): PlaceView(id: id)
            case .item(let id): ItemView(id: id)
            case .inventory(let id): InventoryView(id: id)
            case .label(let code, let name): LabelView(code: code, name: name)
            }
        }
    }
}

/// Frame of a form in a sheet: cancel, save, and the reason if saving failed.
/// A form that creates something can go on to print its label.
struct FormSheet<Fields: View>: View {
    @Environment(Session.self) private var session
    @Environment(\.dismiss) private var dismiss
    let title: String
    var canSave = true
    var printable = false
    /// Returns the path of what was saved, for its label.
    let save: () async throws -> String?
    @ViewBuilder let fields: Fields

    @State private var busy = false
    @State private var problem: String?
    @State private var label: Labelled?

    private struct Labelled: Decodable { let code: String; let name: String }

    var body: some View {
        NavigationStack {
            if let label {
                LabelView(code: label.code, name: label.name)
                    .toolbar { Button("Fertig") { dismiss() } }
            } else {
                form
            }
        }
        .interactiveDismissDisabled(busy)
    }

    private var form: some View {
        Form {
            if let problem { Text(problem).foregroundStyle(.red) }
            fields
            if printable {
                Button("Speichern und Etikett drucken", systemImage: "printer") { submit(printing: true) }
                    .disabled(busy || !canSave)
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Speichern") { submit(printing: false) }.disabled(busy || !canSave)
            }
        }
    }

    private func submit(printing: Bool) {
        busy = true
        problem = nil
        Task {
            do {
                let path = try await save()
                // Everything is saved by now, so a problem with the label must not bring the form back.
                if printing, let path { await session.attempt { label = try await session.get(path) } }
                if label == nil { dismiss() }
            } catch {
                problem = error.localizedDescription
            }
            busy = false
        }
    }
}
