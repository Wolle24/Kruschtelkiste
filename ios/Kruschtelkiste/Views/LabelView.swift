import PDFKit
import SwiftUI

/// Prints labels for places and items over AirPrint. Shown in a sheet.
struct LabelView: View {
    @Environment(Session.self) private var session
    let codes: [String]
    let name: String
    /// Closes the sheet when this page was opened from another one inside it.
    var close: (() -> Void)?
    @Environment(\.dismiss) private var dismiss

    @AppStorage("labelFormat") private var format = ""
    @State private var copies = 1
    @State private var first = 1
    @State private var pdf: Data?

    init(code: String, name: String) {
        codes = [code]
        self.name = name
    }

    init(codes: [String], close: @escaping () -> Void) {
        self.codes = codes
        self.close = close
        name = codes.count == 1 ? "1 Etikett" : "\(codes.count) Etiketten"
    }

    /// The server prints at most 480 labels at once.
    static let most = 480

    private struct Request: Equatable { let format: String; let copies: Int; let first: Int }

    var body: some View {
        Loaded { try await session.get("/labels") as LabelSettings } page: { page($0) }
            .navigationTitle("Etikett")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Fertig") { if let close { close() } else { dismiss() } } }
    }

    @ViewBuilder
    private func page(_ settings: LabelSettings) -> some View {
        if settings.address.isEmpty {
            ContentUnavailableView {
                Label("Adresse fehlt noch", systemImage: "qrcode")
            } description: {
                Text("Lege im Browser auf der Seite „Etiketten“ einmal fest, wohin die QR-Codes führen sollen.")
            } actions: {
                if let url = session.server?.url { Link("Im Browser öffnen", destination: url.appending(path: "etiketten")) }
            }
        } else {
            let chosen = settings.formats.first { $0.id == format } ?? settings.formats[0]
            Form {
                Section(name) {
                    Picker("Etiketten", selection: Binding { chosen.id } set: { format = $0 }) {
                        ForEach(settings.formats) { Text($0.name).tag($0.id) }
                    }
                    .pickerStyle(.navigationLink)
                    Stepper(codes.count == 1 ? "Anzahl: \(copies)" : "Von jedem: \(copies)", value: $copies, in: 1...max(1, min(100, Self.most / codes.count)))
                    if chosen.sheet > 0 {
                        Stepper("Erstes freies Etikett: \(first)", value: $first, in: 1...chosen.sheet)
                    }
                    Button("Drucken", systemImage: "printer") { if let pdf { Printer.shared.print(pdf, name: name) } }.disabled(pdf == nil)
                }
                Section {
                    if let pdf { Preview(data: pdf).frame(height: chosen.sheet > 0 ? 380 : 160) } else { ProgressView() }
                } footer: {
                    if chosen.sheet > 0 { Text("Gezählt wird von links nach rechts, dann nach unten.") }
                }
            }
            .task(id: Request(format: chosen.id, copies: copies, first: first)) {
                if pdf != nil { try? await Task.sleep(for: .milliseconds(300)) }
                guard !Task.isCancelled else { return }
                await session.attempt {
                    pdf = try await session.labelPDF(codes: codes, copies: copies, format: chosen.id, skip: chosen.sheet > 0 ? first - 1 : 0)
                }
            }
        }
    }
}

private struct Preview: UIViewRepresentable {
    let data: Data

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {
        if view.document?.dataRepresentation() != data { view.document = PDFDocument(data: data) }
    }
}

private final class Printer: NSObject, UIPrintInteractionControllerDelegate {
    static let shared = Printer()
    private var page = CGSize.zero

    func print(_ pdf: Data, name: String) {
        guard let first = PDFDocument(data: pdf)?.page(at: 0) else { return }
        page = first.bounds(for: .mediaBox).size
        let info = UIPrintInfo.printInfo()
        info.jobName = "Etikett \(name)"
        info.outputType = .general
        info.orientation = page.width > page.height ? .landscape : .portrait
        let controller = UIPrintInteractionController.shared
        controller.printInfo = info
        controller.printingItem = pdf
        controller.delegate = self
        // iPad needs a place to point at.
        if UIDevice.current.userInterfaceIdiom == .pad,
           let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first {
            controller.present(from: CGRect(x: window.bounds.midX, y: window.bounds.midY, width: 1, height: 1), in: window, animated: true)
        } else {
            controller.present(animated: true)
        }
    }

    /// Picks the paper that matches the label, so the printer does not scale it.
    func printInteractionController(_ controller: UIPrintInteractionController, choosePaper papers: [UIPrintPaper]) -> UIPrintPaper {
        UIPrintPaper.bestPaper(forPageSize: page, withPapersFrom: papers)
    }
}
