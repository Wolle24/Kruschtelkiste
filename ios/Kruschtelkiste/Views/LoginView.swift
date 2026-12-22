import SwiftUI

struct LoginView: View {
    @Environment(Session.self) private var session
    @State private var address = ""
    @State private var name = ""
    @State private var password = ""
    @State private var accessID = ""
    @State private var accessSecret = ""
    @State private var busy = false
    @State private var problem: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Adresse", text: $address, prompt: Text("lager.example.de"))
                        .keyboardType(.URL).textContentType(.URL)
                    TextField("Name", text: $name).textContentType(.username)
                    SecureField("Passwort", text: $password).textContentType(.password)
                } footer: {
                    Text("Adresse, Name und Passwort sind dieselben wie im Browser.")
                }
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

                if let problem { Text(problem).foregroundStyle(.red) }
                Button(busy ? "Moment …" : "Anmelden", action: signIn)
                    .disabled(busy || address.isEmpty || name.isEmpty || password.isEmpty)

                Section {
                    DisclosureGroup("Cloudflare Access") {
                        TextField("Client-ID", text: $accessID)
                        SecureField("Client-Secret", text: $accessSecret)
                    }
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                } footer: {
                    Text("Nur nötig, wenn vor deinem Server zusätzlich eine Anmeldung von Cloudflare liegt.")
                }
            }
            .navigationTitle("Kruschtelkiste")
        }
        .onAppear {
            guard let last = session.lastServer else { return }
            address = last.url.absoluteString
            accessID = last.accessID
            accessSecret = last.accessSecret
        }
    }

    private func signIn() {
        guard let url = Server.address(address) else {
            problem = "Diese Adresse verstehe ich nicht. Sie sieht etwa so aus: lager.example.de"
            return
        }
        busy = true
        problem = nil
        Task {
            do {
                let server = Server(url: url, accessID: accessID.trimmingCharacters(in: .whitespaces),
                                    accessSecret: accessSecret.trimmingCharacters(in: .whitespaces))
                try await session.signIn(server, name: name, password: password)
            } catch {
                problem = error.localizedDescription
            }
            busy = false
        }
    }
}
