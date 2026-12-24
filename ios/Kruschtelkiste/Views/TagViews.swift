import SwiftUI

/// Tags as one text with commas. Those that exist already are offered below while typing.
struct TagField: View {
    @Environment(Session.self) private var session
    let title: String
    @Binding var text: String
    @State private var tags: [Tag] = []

    var body: some View {
        Group {
            TextField(title, text: $text).textInputAutocapitalization(.never).autocorrectionDisabled()
            let offers = Format.offers(tags.map(\.name), for: text)
            if !offers.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(offers, id: \.self) { name in
                            Button(name) { text = Format.taking(name, into: text) }
                        }
                    }
                    .buttonStyle(.bordered).buttonBorderShape(.capsule)
                }
                .scrollIndicators(.hidden)
            }
        }
        .task { if let all: [Tag] = try? await session.get("/tags") { tags = all } }
    }
}

/// Changes the tags of several items at once. Shown in a sheet.
struct TagsForm: View {
    @Environment(Session.self) private var session
    let items: [Item]
    @State private var chosen: Set<Int>
    @State private var add = ""
    @State private var remove: Set<String> = []

    /// With `all`, every item starts out chosen.
    init(items: [Item], all: Bool) {
        self.items = items
        _chosen = State(initialValue: all ? Set(items.map(\.id)) : [])
    }

    private struct Change: Encodable { let items: [Int]; let add: [String]; let remove: [String] }

    /// The tags on the chosen items, each once.
    private var present: [String] {
        var seen: Set<String> = []
        return items.filter { chosen.contains($0.id) }.flatMap(\.tags)
            .filter { seen.insert($0.lowercased()).inserted }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    private var change: Change {
        Change(items: items.map(\.id).filter(chosen.contains), add: Format.tags(add), remove: present.filter(remove.contains))
    }

    var body: some View {
        FormSheet(title: "Schlagwörter", canSave: !chosen.isEmpty && !(change.add.isEmpty && change.remove.isEmpty)) {
            try await session.send("POST", "/items/tags", change)
            return nil
        } fields: {
            Section("Hinzufügen") { TagField(title: "Schlagwörter, mit Komma getrennt", text: $add) }
            if !present.isEmpty {
                Section("Entfernen") {
                    ForEach(present, id: \.self) { name in
                        CheckRow(title: name, on: remove.contains(name)) { remove.formSymmetricDifference([name]) }
                    }
                }
            }
            Section {
                ForEach(items) { item in
                    CheckRow(title: item.name, detail: item.tags.joined(separator: ", "), on: chosen.contains(item.id)) {
                        chosen.formSymmetricDifference([item.id])
                    }
                }
            } header: {
                CheckHeader(title: "\(chosen.count) von \(items.count) Artikeln", all: chosen.count == items.count) {
                    chosen = chosen.count == items.count ? [] : Set(items.map(\.id))
                }
            }
        }
    }
}

/// A row that is switched on and off by tapping it.
struct CheckRow: View {
    let title: String
    var detail = ""
    let on: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: 12) {
                Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.title2)
                VStack(alignment: .leading) {
                    Text(title).foregroundStyle(Color.primary)
                    if !detail.isEmpty { Text(detail).font(.caption).foregroundStyle(.secondary) }
                }
                .multilineTextAlignment(.leading)
            }
        }
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct CheckHeader: View {
    let title: String
    let all: Bool
    let toggle: () -> Void

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            Button(all ? "Keinen" : "Alle", action: toggle).font(.subheadline)
                .accessibilityLabel(all ? "Keinen auswählen" : "Alle auswählen")
        }
        .textCase(nil)
    }
}
