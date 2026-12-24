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
                    VStack(spacing: 12) {
                        Image(systemName: "archivebox.fill").font(.system(size: 56)).foregroundStyle(.tint).accessibilityHidden(true)
                        Text("Kruschtelkiste").font(.largeTitle.bold())
                        Text("Melde dich mit denselben Daten an wie im Browser.").foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                }
                .listRowBackground(Color.clear)
                Section {
                    TextField("Adresse, z. B. lager.example.de", text: $address)
                        .keyboardType(.URL).textContentType(.URL)
                    TextField("Name", text: $name).textContentType(.username)
                    SecureField("Passwort", text: $password).textContentType(.password)
                }
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

                if let problem { Text(problem).foregroundStyle(.red) }
                Section {
                    Button(action: signIn) {
                        Text(busy ? "Moment …" : "Anmelden").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                    .disabled(busy || address.isEmpty || name.isEmpty || password.isEmpty)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }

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
