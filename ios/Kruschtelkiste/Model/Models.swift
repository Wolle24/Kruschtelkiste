import Foundation

struct Ref: Codable, Hashable, Identifiable {
    let id: Int
    let name: String
}

struct Place: Codable, Hashable, Identifiable {
    let id: Int
    let parentId: Int?
    let name: String
    let notes: String
    let code: String
    let photo: String
    let items: Int
}

enum Counting: String, Codable {
    case exact, rough
}

struct Item: Codable, Hashable, Identifiable {
    let id: Int
    let name: String
    let notes: String
    let tags: [String]
    let unit: String
    let counting: Counting
    let minQty: Double?
    let code: String
    let photo: String
    let total: Double
    let low: Bool
    /// Missing on servers that cannot scan barcodes yet.
    let barcodes: [String]?
    /// Put away by scanning or with a photo only; still needs a name.
    let unnamed: Bool?
}

/// One item inside a place. The server sends the item's fields and the quantity side by side.
struct StoredItem: Decodable, Hashable, Identifiable {
    let item: Item
    let qty: Double
    var id: Int { item.id }

    private enum Keys: String, CodingKey { case qty }

    init(from decoder: Decoder) throws {
        item = try Item(from: decoder)
        qty = try decoder.container(keyedBy: Keys.self).decode(Double.self, forKey: .qty)
    }
}

struct PlaceDetail: Decodable {
    let place: Place
    let path: [Ref]
    let children: [Place]
    let contents: [StoredItem]

    private enum Keys: String, CodingKey { case path, children, contents }

    init(from decoder: Decoder) throws {
        place = try Place(from: decoder)
        let c = try decoder.container(keyedBy: Keys.self)
        path = try c.decode([Ref].self, forKey: .path)
        children = try c.decode([Place].self, forKey: .children)
        contents = try c.decode([StoredItem].self, forKey: .contents)
    }
}

/// Where an item lies, and how much of it.
struct Spot: Codable, Hashable, Identifiable {
    let locationId: Int
    let path: [Ref]
    let qty: Double
    var id: Int { locationId }
}

struct Movement: Codable, Hashable, Identifiable {
    let id: Int
    let at: Date
    let user: String
    let location: Ref?
    let kind: String
    let delta: Double
    let qtyAfter: Double
    let undone: Bool

    var canUndo: Bool { !undone && location != nil && kind != "undo" && kind != "move" }
}

struct FoundItem: Decodable, Hashable, Identifiable {
    let item: Item
    let places: [Spot]
    var id: Int { item.id }

    private enum Keys: String, CodingKey { case places }

    init(from decoder: Decoder) throws {
        item = try Item(from: decoder)
        places = try decoder.container(keyedBy: Keys.self).decode([Spot].self, forKey: .places)
    }
}

/// One piece booked by scanning.
struct Booking: Decodable {
    var item: FoundItem
    let path: [Ref]
    /// What lies there now.
    var qty: Double
    /// Can be undone; none if a rough level stayed the same.
    var movement: Int?
    var created: Bool
    /// How the search for a new barcode ended.
    let lookup: String

    /// Why there is no name yet.
    var reason: String? {
        guard item.item.unnamed == true else { return nil }
        switch lookup {
        case "missing": return "Open Food Facts kennt es nicht."
        case "failed": return "Open Food Facts war nicht erreichbar."
        default: return nil
        }
    }
}

struct ItemDetail: Decodable {
    let item: Item
    let places: [Spot]
    let movements: [Movement]

    private enum Keys: String, CodingKey { case places, movements }

    init(from decoder: Decoder) throws {
        item = try Item(from: decoder)
        let c = try decoder.container(keyedBy: Keys.self)
        places = try c.decode([Spot].self, forKey: .places)
        movements = try c.decode([Movement].self, forKey: .movements)
    }
}

struct LabelSettings: Decodable {
    struct Format: Decodable, Hashable, Identifiable {
        let id: String
        let name: String
        /// Labels on one A4 sheet, or 0 for a label printer.
        let sheet: Int
    }
    let address: String
    let formats: [Format]
}

// MARK: - Requests

struct PlaceInput: Encodable {
    var parentId: Int?
    var name = ""
    var notes = ""
}

struct ItemInput: Encodable {
    var name = ""
    var notes = ""
    var tags: [String] = []
    var unit = "Stück"
    var counting = Counting.exact
    var minQty: Double?
    var locationId: Int?
    var qty: Double = 0
    /// Left out, they stay as they are.
    var barcodes: [String]?
    var unnamed: Bool?
}

struct Count: Encodable {
    let itemId: Int
    let qty: Double
}

/// A page the app can jump to, also from a scanned label.
enum Route: Hashable {
    case place(Int)
    case item(Int)
}

/// One page on the way through the app. SwiftUI marks every link whose value is already on the way as
/// selected. A page can link to one that lies before it, so the id of the page keeps the values apart.
struct Step: Hashable {
    let route: Route
    let page: UUID

    private static let start = UUID()

    init(route: Route, page: UUID) {
        self.route = route
        self.page = page
    }

    /// A step from one of the lists where everything starts.
    init(_ route: Route) { self.init(route: route, page: Step.start) }
}

struct Tag: Decodable {
    let name: String
    let count: Int
}
