import AVFoundation
import SwiftUI
import VisionKit

/// Opens what a label belongs to, or books one piece in or out with every scan.
struct ScanView: View {
    @Environment(Session.self) private var session
    @Environment(\.scenePhase) private var phase
    @Environment(\.verticalSizeClass) private var height
    let visible: Bool

    private enum Mode: String { case open, buy, take }
    @AppStorage("scanModus") private var mode = Mode.open
    /// The place for the shopping, remembered on this device. 0 is none.
    @AppStorage("scanOrt") private var stored = 0

    @State private var path: [Step] = []
    @State private var allowed = AVCaptureDevice.authorizationStatus(for: .video) == .authorized
    @State private var denied = false
    @State private var typed = ""
    @State private var typing = false
    @State private var hint: String?

    @State private var lines: [Line] = []
    /// Scanning can be faster than the answers, so the codes wait for each other.
    /// Each keeps whether it is taken out, because the mode can change in the meantime.
    @State private var waiting: [(code: String, take: Bool)] = []
    @State private var busy = false
    @State private var booked = 0
    @State private var failed = 0

    @State private var source: PhotoSource?
    /// The line that gets the next photo; none for something without a barcode.
    @State private var target: Line.ID?
    @State private var naming = false

    /// One line for each item and place, the latest on top.
    private struct Line: Identifiable {
        struct ID: Hashable { let item: Int; let place: Int }
        var booking: Booking
        let taken: Bool
        /// How many scans are in it.
        var scans = 1
        var id: ID { ID(item: booking.item.id, place: booking.path.last?.id ?? 0) }
        /// The same thing can lie in several places, and the scan only guesses which one it came from.
        var others: [Spot] { taken && booking.movement != nil ? booking.item.places.filter { $0.id != id.place } : [] }
    }

    private var place: Int? { session.places.contains { $0.id == stored } ? stored : nil }
    private var active: Bool { visible && path.isEmpty && phase == .active && !typing && source == nil && !naming && !(mode == .open && busy) }

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                Picker("Was soll ein Scan tun?", selection: $mode) {
                    Text("Öffnen").tag(Mode.open)
                    Text("Einkauf").tag(Mode.buy)
                    Text("Entnahme").tag(Mode.take)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal).padding(.vertical, 8)
                // Sideways on iPhone there is no room for a list below the camera.
                let layout = height == .compact ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
                layout {
                    camera
                    if mode != .open { bookings }
                }
            }
            .pageBackground()
            .navigationTitle("Scannen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button(mode == .open ? "Kurzcode eingeben" : "Barcode eingeben", systemImage: "keyboard") { typing = true } }
            .alert(mode == .open ? "Kurzcode" : "Barcode", isPresented: $typing) {
                TextField(mode == .open ? "Kurzcode" : "Barcode", text: $typed).textInputAutocapitalization(.characters).autocorrectionDisabled()
                Button("Abbrechen", role: .cancel) { typed = "" }
                Button(mode == .open ? "Öffnen" : "Buchen") {
                    found(typed, byHand: true)
                    typed = ""
                }
            } message: {
                Text(mode == .open ? "Er steht auf dem Etikett unter dem Namen." : "Die Zahl unter den Strichen oder der Kurzcode vom Etikett.")
            }
            .routes()
        }
        .photoSource($source, picked: keep)
        .sheet(isPresented: $naming) { NamingView() }
        .task(id: visible) {
            guard visible, !allowed, DataScannerViewController.isSupported else { return }
            allowed = await AVCaptureDevice.requestAccess(for: .video)
            denied = !allowed
        }
        .onChange(of: mode) { hint = nil }
        .sensoryFeedback(.success, trigger: path) { $1.count == 1 && $0.isEmpty && mode == .open }
        .sensoryFeedback(.success, trigger: booked)
        .sensoryFeedback(.error, trigger: failed)
    }

    @ViewBuilder
    private var camera: some View {
        if !DataScannerViewController.isSupported {
            // While booking, the list needs the room.
            if mode == .open {
                ContentUnavailableView {
                    Label("Dieses Gerät kann nicht scannen", systemImage: "qrcode.viewfinder")
                } description: {
                    Text("Tippe stattdessen den Kurzcode vom Etikett ein.")
                } actions: {
                    Button("Kurzcode eingeben") { typing = true }.buttonStyle(.borderedProminent)
                }
            }
        } else if denied {
            ContentUnavailableView {
                Label("Kein Zugriff auf die Kamera", systemImage: "camera")
            } actions: {
                Link("Einstellungen öffnen", destination: URL(string: UIApplication.openSettingsURLString)!)
            }
            .frame(maxHeight: mode == .open ? .infinity : 220)
        } else if allowed {
            Scanner(active: active) { found($0) }
                .frame(maxHeight: mode == .open || height == .compact ? .infinity : 260)
                .clipped()
                .ignoresSafeArea(edges: mode == .open ? .bottom : [])
                .overlay(alignment: .bottom) {
                    if mode == .open || hint != nil {
                        Text(hint ?? "Halte die Kamera auf ein Etikett oder einen Barcode.")
                            .font(.subheadline).padding(.horizontal, 16).padding(.vertical, 10)
                            .background(.regularMaterial, in: .capsule).padding()
                    }
                }
        } else {
            Color.clear.frame(maxHeight: mode == .open ? .infinity : 0)
        }
    }

    private var bookings: some View {
        List {
            Section {
                Picker(mode == .buy ? "Neues kommt nach" : "Zuerst aus", selection: Binding { place ?? 0 } set: { stored = $0 }) {
                    Text(mode == .buy ? "Bitte wählen" : "Egal, woher").tag(0)
                    ForEach(TreeRow.rows(session.places)) { Text($0.path).tag($0.id) }
                }
                if mode == .buy {
                    Menu {
                        PhotoButtons(source: photo(for: nil))
                    } label: {
                        Label("Ohne Barcode: nur Foto", systemImage: "camera")
                    }
                    .disabled(place == nil)
                }
                if session.unnamed > 0 {
                    Button("\(session.unnamed) noch zu benennen", systemImage: "pencil") { naming = true }
                }
            } footer: {
                Text(mode == .buy ? "Jeder Scan legt ein Stück dazu. Was hier oder weiter innen schon einen Platz hat, wird dort eingebucht."
                                  : place == nil ? "Jeder Scan nimmt ein Stück heraus."
                                  : "Jeder Scan nimmt ein Stück heraus. Liegt es dort nicht, wird es an seinem Platz ausgebucht.")
            }
            if !lines.isEmpty || busy {
                Section {
                    ForEach(lines) { row($0) }
                } header: {
                    HStack {
                        Text("Gerade gebucht")
                        if busy { ProgressView().controlSize(.small) }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
    }

    private func row(_ line: Line) -> some View {
        let item = line.booking.item.item
        return HStack(alignment: .top, spacing: 12) {
            Thumb(name: item.photo, symbol: "shippingbox")
            VStack(alignment: .leading, spacing: 8) {
                NavigationLink(value: Step(.item(item.id))) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name).font(.headline)
                        Text(Format.path(line.booking.path)).font(.subheadline).foregroundStyle(.secondary)
                        if let reason = line.booking.reason { Text(reason).font(.caption).foregroundStyle(.orange) }
                    }
                }
                StockControl(item: item, place: line.id.place, qty: line.booking.qty)
                    .environment(\.reload, Reload(page: nil) { await refresh(line.id) })
                HStack {
                    if line.booking.movement != nil {
                        Button("Rückgängig", systemImage: "arrow.uturn.backward") { undo(line) }
                    }
                    if item.unnamed == true && item.photo.isEmpty {
                        Menu {
                            PhotoButtons(source: photo(for: line.id))
                        } label: {
                            Label("Foto", systemImage: "camera")
                        }
                    }
                }
                .font(.subheadline)
                .buttonStyle(.borderless)
                if !line.others.isEmpty {
                    Menu {
                        ForEach(line.others) { spot in
                            Button(Format.path(spot.path)) { take(line, from: spot.id) }
                        }
                    } label: {
                        Label("Woanders entnommen?", systemImage: "arrow.triangle.swap")
                    }
                    .font(.subheadline)
                }
            }
        }
    }

    private func photo(for line: Line.ID?) -> Binding<PhotoSource?> {
        Binding { source } set: { target = line; source = $0 }
    }

    // MARK: Scanning

    private func found(_ text: String, byHand: Bool = false) {
        guard let code = Format.code(in: text) ?? Format.barcode(in: text) else {
            hint = "Das ist kein Barcode und kein Etikett der Kruschtelkiste."
            if byHand { session.problem = hint }
            return
        }
        hint = nil
        if mode == .open {
            guard !busy else { return }
            busy = true
            Task {
                await session.attempt { path = [Step(try await session.resolve(code))] }
                busy = false
            }
            return
        }
        waiting.append((code, mode == .take))
        guard !busy else { return }
        busy = true
        Task {
            while !waiting.isEmpty {
                let next = waiting.removeFirst()
                do {
                    try await book(next.code, take: next.take)
                } catch is CancellationError {
                } catch {
                    failed += 1
                    session.problem = error.localizedDescription
                }
            }
            busy = false
        }
    }

    private func book(_ code: String, take: Bool) async throws {
        // The label of a place chooses that place.
        if Format.code(in: code) != nil, case .place(let id) = try await session.resolve(code) {
            stored = id
            hint = "Ort: \(session.places.first { $0.id == id }?.name ?? "gewählt")"
            booked += 1
            return
        }
        guard take || place != nil else { throw Failure(text: "Bitte zuerst den Ort wählen, an den die Ware kommt.") }
        try await scan(code, at: place, take: take)
    }

    private func scan(_ code: String, at place: Int?, take: Bool) async throws {
        struct Scan: Encodable { let code: String; let locationId: Int?; let take: Bool }
        show(try await session.post("/scans", Scan(code: code, locationId: place, take: take)), taken: take)
    }

    private func show(_ booking: Booking, taken: Bool) {
        var line = Line(booking: booking, taken: taken)
        if let old = lines.first(where: { $0.id == line.id }) {
            line.scans = old.scans + 1
            line.booking.created = old.booking.created || booking.created
        }
        lines.removeAll { $0.id == line.id }
        lines.insert(line, at: 0)
        booked += 1
    }

    private func refresh(_ id: Line.ID) async {
        await session.attempt {
            let found: FoundItem = try await session.get("/items/\(id.item)")
            guard let at = lines.firstIndex(where: { $0.id == id }) else { return }
            let qty = found.places.first { $0.id == id.place }?.qty ?? 0
            // Changed by hand by now, so the last scan alone can no longer be taken back.
            if qty != lines[at].booking.qty { lines[at].booking.movement = nil }
            lines[at].booking.item = found
            lines[at].booking.qty = qty
        }
    }

    private func undo(_ line: Line) {
        guard let movement = line.booking.movement else { return }
        Task {
            await session.attempt {
                // A new item that was scanned once by mistake leaves nothing behind.
                if line.booking.created && line.scans == 1 && line.booking.qty == 1 {
                    try await session.send("DELETE", "/items/\(line.id.item)")
                } else {
                    try await session.send("POST", "/movements/\(movement)/undo")
                }
                lines.removeAll { $0.id == line.id }
            }
        }
    }

    /// Books the last piece out of another place instead.
    private func take(_ line: Line, from place: Int) {
        guard let movement = line.booking.movement else { return }
        Task {
            await session.attempt {
                try await session.send("POST", "/movements/\(movement)/undo")
                lines.removeAll { $0.id == line.id }
                try await scan(line.booking.item.item.code, at: place, take: true)
            }
        }
    }

    /// Takes the photo for a scanned line, or puts away something without a barcode.
    private func keep(_ image: UIImage) {
        let line = target
        Task {
            await session.attempt {
                if let line {
                    try await session.setPhoto(image, at: "/items/\(line.item)")
                    await refresh(line)
                    return
                }
                guard let place else { return }
                let id = try await session.create("/items", ItemInput(locationId: place, qty: 1, unnamed: true))
                // The item is saved by now, so it is shown even if the photo fails.
                await session.attempt { try await session.setPhoto(image, at: "/items/\(id)") }
                let detail: ItemDetail = try await session.get("/items/\(id)")
                let found: FoundItem = try await session.get("/items/\(id)")
                show(Booking(item: found, path: found.places.first?.path ?? [], qty: 1, movement: detail.movements.first?.id, created: true, lookup: ""), taken: false)
            }
        }
    }
}

/// Everything that was put away without a name, to be named in peace.
struct NamingView: View {
    @Environment(Session.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var item: Item?

    var body: some View {
        NavigationStack {
            Loaded { try await session.get("/items", query: ["unnamed": "1"]) as [FoundItem] } page: { items in
                List(items) { found in
                    Button { item = found.item } label: {
                        HStack(spacing: 12) {
                            Thumb(name: found.item.photo, symbol: "shippingbox")
                            VStack(alignment: .leading, spacing: 2) {
                                Text(found.item.barcodes?.first.map { "Barcode \($0)" } ?? "Ohne Barcode").foregroundStyle(Color.primary)
                                ForEach(found.places) { spot in
                                    Text("\(Format.path(spot.path)): \(Format.amount(spot.qty, of: found.item))")
                                        .font(.subheadline).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    .swipeActions {
                        if found.item.barcodes?.isEmpty == false {
                            Button("Nachschlagen", systemImage: "magnifyingglass") {
                                Task { await session.attempt { try await session.send("POST", "/items/\(found.id)/lookup") } }
                            }
                            .tint(.indigo)
                        }
                    }
                }
                .overlay {
                    if items.isEmpty { ContentUnavailableView("Alles hat einen Namen", systemImage: "checkmark.circle") }
                }
            }
            .navigationTitle("Noch zu benennen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Fertig") { dismiss() } }
        }
        .sheet(item: $item) { ItemForm(item: $0) }
    }
}

/// Chooses a place from the list or by scanning its label.
struct ScannedPlacePicker: View {
    let title: String
    @Binding var selection: Int?
    @State private var scanning = false

    var body: some View {
        PlacePicker(title: title, selection: $selection)
        Button("Etikett des Ortes scannen", systemImage: "qrcode.viewfinder") { scanning = true }
            .sheet(isPresented: $scanning) { PlaceScanView { selection = $0 } }
            .sensoryFeedback(.success, trigger: selection) { $1 != nil }
    }
}

/// Reads the label of one place and closes.
private struct PlaceScanView: View {
    @Environment(Session.self) private var session
    @Environment(\.dismiss) private var dismiss
    let found: (Int) -> Void

    @State private var allowed = AVCaptureDevice.authorizationStatus(for: .video) == .authorized
    @State private var denied = false
    @State private var typed = ""
    @State private var busy = false
    @State private var hint: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if DataScannerViewController.isSupported && allowed {
                    Scanner(active: !busy) { read($0) }.clipped()
                } else if denied {
                    ContentUnavailableView {
                        Label("Kein Zugriff auf die Kamera", systemImage: "camera")
                    } actions: {
                        Link("Einstellungen öffnen", destination: URL(string: UIApplication.openSettingsURLString)!)
                    }
                } else {
                    Spacer()
                }
                VStack(spacing: 12) {
                    Text(hint ?? "Halte die Kamera auf das Etikett oder tippe den Kurzcode ein.")
                        .font(.subheadline).foregroundStyle(hint == nil ? Color.secondary : .orange)
                        .multilineTextAlignment(.center)
                    HStack {
                        TextField("Kurzcode", text: $typed)
                            .textInputAutocapitalization(.characters).autocorrectionDisabled()
                            .textFieldStyle(.roundedBorder)
                            .onSubmit { read(typed) }
                        Button("Übernehmen") { read(typed) }.buttonStyle(.borderedProminent).disabled(busy || typed.isEmpty)
                    }
                }
                .padding()
            }
            // Not pageBackground: that would leave the field behind the keyboard.
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { Color(.systemGroupedBackground).ignoresSafeArea() }
            .navigationTitle("Ort scannen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } } }
        }
        .task {
            guard !allowed, DataScannerViewController.isSupported else { return }
            allowed = await AVCaptureDevice.requestAccess(for: .video)
            denied = !allowed
        }
    }

    private func read(_ text: String) {
        guard !busy else { return }
        guard let code = Format.code(in: text) else {
            hint = "Das ist kein Etikett eines Ortes."
            return
        }
        busy = true
        Task {
            do {
                if case .place(let id) = try await session.resolve(code) {
                    found(id)
                    dismiss()
                } else {
                    hint = "Das Etikett gehört zu einem Artikel, nicht zu einem Ort."
                }
            } catch is CancellationError {
            } catch {
                hint = error.localizedDescription
            }
            busy = false
        }
    }
}

private struct Scanner: UIViewControllerRepresentable {
    let active: Bool
    let found: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.qr, .ean13, .ean8])], isHighlightingEnabled: true)
        scanner.delegate = context.coordinator
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
        context.coordinator.found = found
        context.coordinator.active = active
        if active {
            try? scanner.startScanning()
        } else {
            scanner.stopScanning()
        }
    }

    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) {
        scanner.stopScanning()
    }

    func makeCoordinator() -> Coordinator { Coordinator(found: found) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        var found: (String) -> Void
        var active = false {
            didSet {
                // What is still in front of the camera after a break was already counted.
                if active && !oldValue { seen = seen.mapValues { _ in .now } }
            }
        }
        /// When each code was last in sight. It counts again only after it was gone for a moment.
        private var seen: [String: Date] = [:]

        init(found: @escaping (String) -> Void) { self.found = found }

        private func codes(_ items: [RecognizedItem]) -> [String] {
            items.compactMap { if case .barcode(let code) = $0 { code.payloadStringValue } else { nil } }
        }

        func dataScanner(_ scanner: DataScannerViewController, didAdd added: [RecognizedItem], allItems: [RecognizedItem]) {
            for code in codes(added) {
                let last = seen.updateValue(.now, forKey: code) ?? .distantPast
                if Date.now.timeIntervalSince(last) > 1.5 { return found(code) }
            }
        }

        func dataScanner(_ scanner: DataScannerViewController, didUpdate updated: [RecognizedItem], allItems: [RecognizedItem]) {
            for code in codes(updated) { seen[code] = .now }
        }

        func dataScanner(_ scanner: DataScannerViewController, didRemove removed: [RecognizedItem], allItems: [RecognizedItem]) {
            for code in codes(removed) { seen[code] = .now }
        }
    }
}
