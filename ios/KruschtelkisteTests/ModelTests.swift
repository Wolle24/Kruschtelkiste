import XCTest
@testable import Kruschtelkiste

final class ModelTests: XCTestCase {
    private func item(_ counting: String = "exact") throws -> Item {
        let json = #"{"id":2,"name":"Bremsbeläge","notes":"","tags":["Bike"],"unit":"Paar","counting":"\#(counting)","min_qty":1,"code":"7K3MQ","photo":"","total":2,"low":false}"#
        return try Server.decoder.decode(Item.self, from: Data(json.utf8))
    }

    func testCodes() {
        XCTAssertEqual(Format.code(in: "https://lager.example.de/o/7K3MQ"), "7K3MQ")
        XCTAssertEqual(Format.code(in: "HTTP://192.168.1.5:8090/o/7k3mq/"), "7K3MQ")
        XCTAssertEqual(Format.code(in: " 7k3mq "), "7K3MQ")
        for bad in ["", "7K3M", "7K3MQQ", "7K3M0", "https://example.de/7K3MQ", "https://example.de/x/o/7K3MQ", "WIFI:S:x;;"] {
            XCTAssertNil(Format.code(in: bad), bad)
        }
    }

    func testBarcodes() {
        XCTAssertEqual(Format.barcode(in: " 4001724 819004 "), "4001724819004")
        for bad in ["7K3MQ", "1234567", "https://example.de", ""] { XCTAssertNil(Format.barcode(in: bad), bad) }
    }

    func testBookings() throws {
        let json = #"""
        {"item":{"id":2,"name":"Noch ohne Namen","notes":"","tags":[],"unit":"Stück","counting":"exact","min_qty":null,"code":"7K3MQ","photo":"","total":1,"low":false,
         "barcodes":["40084060"],"unnamed":true,"places":[{"location_id":1,"path":[{"id":1,"name":"Keller"}],"qty":1}]},
         "path":[{"id":1,"name":"Keller"}],"qty":1,"movement":null,"created":true,"lookup":"missing"}
        """#
        let booking = try Server.decoder.decode(Booking.self, from: Data(json.utf8))
        XCTAssertEqual(booking.item.item.barcodes, ["40084060"])
        XCTAssertNil(booking.movement)
        XCTAssertNotNil(booking.reason)
        // Servers from before the barcodes do not send these fields.
        XCTAssertNil(try item().unnamed)
    }

    func testQuantities() throws {
        XCTAssertEqual(Format.parse("2,5"), 2.5)
        XCTAssertEqual(Format.parse(" 3 "), 3)
        for bad in ["", "-1", "1.000,5", "abc", "1,"] { XCTAssertNil(Format.parse(bad), bad) }
        XCTAssertEqual(Format.editable(1234.5), "1234,5")
        XCTAssertEqual(Format.amount(2.5, of: try item()), "2,5 Paar")
        XCTAssertEqual(Format.amount(1, of: try item("rough")), "wenig")
    }

    func testTagsAreOffered() {
        let all = ["Bike", "Drohne", "E-Bike"]
        XCTAssertEqual(Format.offers(all, for: ""), all)
        XCTAssertEqual(Format.offers(all, for: "bi"), ["Bike", "E-Bike"])
        XCTAssertEqual(Format.offers(all, for: "bike, "), ["Drohne", "E-Bike"])
        XCTAssertEqual(Format.taking("Bike", into: "bi"), "Bike, ")
        XCTAssertEqual(Format.taking("E-Bike", into: "Drohne, bi"), "Drohne, E-Bike, ")
        XCTAssertEqual(Format.tags(" Bike, ,Drohne, "), ["Bike", "Drohne"])
    }

    func testAddresses() {
        XCTAssertEqual(Server.address("lager.example.de/")?.absoluteString, "https://lager.example.de")
        XCTAssertEqual(Server.address("http://192.168.1.5:8090")?.absoluteString, "http://192.168.1.5:8090")
        for bad in ["", "ftp://x.de", "https://x.de/pfad", "https://"] { XCTAssertNil(Server.address(bad), bad) }
    }

    func testTreeLeavesOutABranch() {
        func place(_ id: Int, _ parent: Int?) -> Place {
            Place(id: id, parentId: parent, name: "P\(id)", notes: "", code: "", photo: "", items: 0)
        }
        let all = [place(1, nil), place(2, 1), place(3, 2), place(4, nil)]
        XCTAssertEqual(TreeRow.rows(all).map(\.path), ["P1", "P1 → P2", "P1 → P2 → P3", "P4"])
        XCTAssertEqual(TreeRow.rows(all, without: 2).map(\.id), [1, 4])
        XCTAssertEqual(TreeRow.rows(all, inside: 2).map(\.path), ["P1 → P2", "P1 → P2 → P3"])
        XCTAssertEqual(TreeRow.rows(all, open: []).map(\.id), [1, 4])
        XCTAssertEqual(TreeRow.rows(all, open: [1]).map(\.id), [1, 2, 4])
        XCTAssertEqual(TreeRow.rows(all).map(\.hasChildren), [true, true, false, false])
    }

    func testNestedAnswers() throws {
        let json = #"""
        {"id":4,"parent_id":3,"name":"Box 1","notes":"","code":"ABCDE","photo":"","items":1,"path":[{"id":4,"name":"Box 1"}],"children":[],
         "contents":[{"id":2,"name":"Litze","notes":"","tags":[],"unit":"m","counting":"exact","min_qty":null,"code":"7K3MQ","photo":"","total":2.5,"low":false,"qty":2.5}]}
        """#
        let detail = try Server.decoder.decode(PlaceDetail.self, from: Data(json.utf8))
        XCTAssertEqual(detail.place.parentId, 3)
        XCTAssertEqual(detail.contents.first?.qty, 2.5)
        XCTAssertNil(detail.contents.first?.item.minQty)
    }

    func testPhotosStayOnTheDevice() async throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        let cache = PhotoCache(folder: folder, limit: 25)
        let photo = Data(repeating: 7, count: 10)
        await cache.save(photo, as: "A.jpg")
        await cache.save(photo, as: "B.jpg")
        await cache.save(photo, as: "C.jpg")
        for (name, age) in [("A.jpg", 30.0), ("B.jpg", 20.0), ("C.jpg", 10.0)] {
            try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -age)], ofItemAtPath: folder.appending(path: name).path)
        }
        // A new start reads the same files. Looking at A makes B the one not seen for the longest time.
        let later = PhotoCache(folder: folder, limit: 25)
        let a = await later.load("A.jpg")
        XCTAssertEqual(a, photo)
        await later.trim()
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted(), ["A.jpg", "C.jpg"])
        await later.clear()
        let gone = await later.load("A.jpg")
        XCTAssertNil(gone)
    }

    func testPhotosAreScaledDown() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let image = UIGraphicsImageRenderer(size: CGSize(width: 2000, height: 1000), format: format).image { $0.fill(CGRect(x: 0, y: 0, width: 9, height: 9)) }
        let small = try XCTUnwrap(UIImage(data: XCTUnwrap(image.forUpload())))
        XCTAssertEqual(small.size, CGSize(width: 1600, height: 800))
    }
}
