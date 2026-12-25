import Foundation

enum Format {
    static let levels = ["leer", "wenig", "voll"]

    private static let german = Locale(identifier: "de_DE")

    static func number(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...3)).locale(german))
    }

    static func amount(_ qty: Double, of item: Item) -> String {
        guard item.counting == .rough else { return "\(number(qty)) \(item.unit)" }
        let level = Int(qty)
        return levels.indices.contains(level) ? levels[level] : "–"
    }

    /// Reads a quantity the way people type it here, with a comma or a point.
    static func parse(_ text: String) -> Double? {
        let clean = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard clean.wholeMatch(of: /[0-9]+(\.[0-9]+)?/) != nil else { return nil }
        return Double(clean)
    }

    /// The editable form of a quantity, without a thousands separator.
    static func editable(_ qty: Double) -> String {
        qty.formatted(.number.precision(.fractionLength(0...3)).grouping(.never).locale(german))
    }

    static func tags(_ text: String) -> [String] {
        text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    /// The existing tags that fit what is being typed after the last comma.
    static func offers(_ all: [String], for text: String) -> [String] {
        let parts = text.split(separator: ",", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
        let typing = parts.last ?? ""
        let used = Set(parts.dropLast())
        return Array(all.filter { name in
            let name = name.lowercased()
            return (typing.isEmpty || name.contains(typing)) && name != typing && !used.contains(name)
        }.prefix(12))
    }

    /// Replaces what is being typed with a whole tag.
    static func taking(_ name: String, into text: String) -> String {
        let done = text.lastIndex(of: ",").map { tags(String(text[..<$0])) } ?? []
        return (done + [name]).joined(separator: ", ") + ", "
    }

    static func path(_ path: [Ref]) -> String {
        path.map(\.name).joined(separator: " → ")
    }

    static func change(_ m: Movement, of item: Item) -> String {
        item.counting == .rough
            ? "jetzt \(amount(m.qtyAfter, of: item))"
            : (m.delta > 0 ? "+" : "−") + amount(abs(m.delta), of: item)
    }

    static func kind(_ m: Movement) -> String {
        switch m.kind {
        case "add": "Eingelagert"
        case "take": "Entnommen"
        case "correct": "Korrigiert"
        case "inventory": "Inventar"
        case "move": "Umgelagert"
        case "undo": "Rückgängig"
        default: m.kind
        }
    }

    /// Finds the short code in a scanned label (`https://…/o/7K3MQ`) or in typed text.
    static func code(in text: String) -> String? {
        var part = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let match = part.firstMatch(of: /^https?:\/\/[^\/]+\/o\/([A-Za-z0-9]+)\/?$/.ignoresCase()) {
            part = String(match.1)
        }
        part = part.uppercased()
        return part.wholeMatch(of: /[2-9A-HJ-KM-NP-TV-Z]{5}/) != nil ? part : nil
    }

    /// Recognizes the number under a barcode; the server checks it in detail.
    static func barcode(in text: String) -> String? {
        let digits = text.filter { !$0.isWhitespace }
        return digits.wholeMatch(of: /[0-9]{8,14}/) != nil ? digits : nil
    }
}

struct TreeRow: Identifiable, Hashable {
    let place: Place
    let depth: Int
    let path: String
    let hasChildren: Bool
    var id: Int { place.id }

    /// Lists all places in tree order. With `without`, that place and everything in it is left out.
    /// With `open`, only what is in these places is listed below them.
    static func rows(_ places: [Place], without: Int? = nil, open: Set<Int>? = nil) -> [TreeRow] {
        let children = Dictionary(grouping: places, by: \.parentId)
        var out: [TreeRow] = []
        func walk(_ parent: Int?, _ depth: Int, _ prefix: String) {
            for place in children[parent] ?? [] where place.id != without {
                let path = prefix + place.name
                out.append(TreeRow(place: place, depth: depth, path: path, hasChildren: children[place.id] != nil))
                if open?.contains(place.id) ?? true { walk(place.id, depth + 1, path + " → ") }
            }
        }
        walk(nil, 0, "")
        return out
    }

    /// Lists a place and everything in it, with full paths.
    static func rows(_ places: [Place], inside id: Int) -> [TreeRow] {
        let all = rows(places)
        guard let start = all.firstIndex(where: { $0.id == id }) else { return [] }
        return [all[start]] + all[(start + 1)...].prefix { $0.depth > all[start].depth }
    }
}
