import SwiftUI

extension EnvironmentValues {
    /// Loads the surrounding page again and returns when it shows the new state.
    @Entry var reload = Reload(page: nil) {}
}

/// Functions can't be compared, so the page they belong to is. Views below are then only drawn again for another page.
struct Reload: Equatable {
    let page: UUID?
    let run: () async -> Void

    static func == (a: Reload, b: Reload) -> Bool { a.page == b.page }
    func callAsFunction() async { await run() }
}

/// Loads a value when the page appears and again after every change.
struct Loaded<Value, Page: View>: View {
    @Environment(Session.self) private var session
    let load: () async throws -> Value
    @ViewBuilder let page: (Value) -> Page

    @State private var value: Value?
    @State private var problem: String?
    @State private var id = UUID()

    var body: some View {
        Group {
            if let value {
                page(value).refreshable { await reload() }.environment(\.reload, Reload(page: id, run: reload))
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

/// The accent color, or white in a selected row that is filled with the accent color itself.
struct RowTint: ShapeStyle {
    var opacity = 1.0

    func resolve(in environment: EnvironmentValues) -> some ShapeStyle {
        environment.backgroundProminence == .increased
            ? AnyShapeStyle(.white.opacity(opacity)) : AnyShapeStyle(.tint.opacity(opacity))
    }
}

struct Thumb: View {
    let name: String
    let symbol: String

    var body: some View {
        Group {
            if name.isEmpty {
                Image(systemName: symbol).font(.title3).foregroundStyle(RowTint())
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(RowTint(opacity: 0.12))
                    .accessibilityHidden(true)
            } else {
                Photo(name: name)
            }
        }
        .frame(width: 52, height: 52)
        .clipShape(.rect(cornerRadius: 12))
    }
}

/// The large photo at the top of a page. Tapping it shows it in full.
struct HeroPhoto: View {
    let name: String
    var height: CGFloat = 220
    @Environment(\.horizontalSizeClass) private var width
    @State private var large = false

    var body: some View {
        if !name.isEmpty {
            Button { large = true } label: {
                Color.clear.frame(height: width == .regular ? 280 : height).overlay { Photo(name: name) }.clipShape(.rect(cornerRadius: 24))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Foto vergrößern")
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            .sheet(isPresented: $large) { FullPhoto(name: name) }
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

/// The tags of an item, small below its name in a list.
struct TagLine: View {
    let tags: [String]

    var body: some View {
        if !tags.isEmpty {
            let names = tags.joined(separator: ", ")
            Text("\(Image(systemName: "tag")) \(names)")
                .font(.caption).foregroundStyle(.secondary)
                .accessibilityLabel("Schlagwörter: \(names)")
        }
    }
}

struct ItemRow: View {
    let found: FoundItem

    var body: some View {
        HStack(spacing: 12) {
            Thumb(name: found.item.photo, symbol: "shippingbox")
            VStack(alignment: .leading, spacing: 2) {
                Text(found.item.name).font(.headline)
                TagLine(tags: found.item.tags)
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

/// Quantity and stepper for one item in one place. Tapping the quantity overwrites it.
struct StockControl: View {
    @Environment(Session.self) private var session
    @Environment(\.reload) private var reload
    let item: Item
    let place: Int
    let qty: Double

    /// Steps the page shows already, and the part of them that is on its way to the server.
    @State private var steps = 0.0
    @State private var sent = 0.0
    @State private var sending = false
    @State private var pause: Task<Void, Never>?
    @State private var editing = false
    @State private var text = ""

    private struct Delta: Encodable { let locationId: Int; let delta: Double }
    private struct Total: Encodable { let locationId: Int; let qty: Double }

    private var shown: Double { max(0, qty + steps) }

    var body: some View {
        HStack {
            if item.counting == .rough {
                Text("Füllstand").foregroundStyle(.secondary)
                Spacer()
                Picker("Füllstand von \(item.name)", selection: Binding { Int(qty) } set: { overwrite(Double($0)) }) {
                    ForEach(Format.levels.indices, id: \.self) { Text(Format.levels[$0]).tag($0) }
                }
                .labelsHidden()
            } else {
                Button(Format.amount(shown, of: item)) {
                    text = Format.editable(shown)
                    editing = true
                }
                .buttonStyle(.borderless)
                .monospacedDigit()
                .accessibilityHint("Menge eingeben")
                Spacer()
                Stepper("Menge von \(item.name)", onIncrement: { step(1) }, onDecrement: shown > 0 ? { step(-min(1, shown)) } : nil)
                    .labelsHidden()
            }
        }
        .sensoryFeedback(.selection, trigger: shown)
        .onChange(of: qty) { settle() }
        .onDisappear(perform: flush)
        .alert("Menge von \(item.name)", isPresented: $editing) {
            TextField("Menge", text: $text).keyboardType(.decimalPad)
            Button("Abbrechen", role: .cancel) {}
            Button("Speichern") {
                if let value = Format.parse(text) { overwrite(value) } else { session.problem = "„\(text)“ ist keine Menge." }
            }
        }
    }

    /// Several quick steps become one booking, and one line in the history.
    private func step(_ change: Double) {
        steps += change
        pause?.cancel()
        pause = Task {
            try? await Task.sleep(for: .milliseconds(600))
            if !Task.isCancelled { flush() }
        }
    }

    private func flush() {
        pause?.cancel()
        guard !sending, steps != 0 else { return }
        sending = true
        sent = steps
        let body = Delta(locationId: place, delta: steps)
        Task {
            await session.attempt {
                try await session.send("POST", "/items/\(item.id)/stock", body)
                await reload()
            }
            settle()
            sending = false
            // Steps made while this was under way.
            flush()
        }
    }

    /// The loaded quantity contains what was sent, or sending failed.
    private func settle() {
        steps -= sent
        sent = 0
    }

    private func overwrite(_ value: Double) {
        pause?.cancel()
        steps = sent
        Task {
            await session.attempt {
                try await session.send("POST", "/items/\(item.id)/stock", Total(locationId: place, qty: value))
                await reload()
            }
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
        // The number pad has no key to close it.
        .scrollDismissesKeyboard(.immediately)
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
