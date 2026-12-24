import SwiftUI
import TrackerCore
import UIKit

/// Email and password sign-in. The first screen when there is no key, and under More while the app still
/// uses the older shared key.
struct SignInView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var url = ""
    @State private var email = ""
    @State private var password = ""
    @State private var key = ""
    @State private var useKey = false
    @State private var busy = false
    @State private var message: String?

    var body: some View {
        Form {
            Section {
                if useKey {
                    SecureField("API key", text: $key)
                } else {
                    TextField("Email", text: $email).textContentType(.username).keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
                    SecureField("Password", text: $password).textContentType(.password)
                }
                TextField("https://tracker.example.com", text: $url).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
            } footer: {
                if let text = message ?? model.signInNotice { Text(text).foregroundStyle(Theme.amber) }
            }

            Section {
                Button { Task { await submit() } } label: {
                    HStack { Text(useKey ? "Connect" : "Sign in").fontWeight(.bold); if busy { Spacer(); ProgressView() } }
                }
                .disabled(busy || url.isEmpty || (useKey ? key.isEmpty : email.isEmpty || password.isEmpty))
                if !useKey {
                    Button("Forgot password?") { Task { await reset() } }.disabled(busy || email.isEmpty)
                }
            }

            Section {
                Button(useKey ? "Sign in with email instead" : "Use an API key instead") { useKey.toggle(); message = nil }
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Sign in")
        .onAppear { if url.isEmpty { url = model.baseURL } }
        .errorBanner()
    }

    private func submit() async {
        busy = true
        message = nil
        if useKey {
            await model.saveConnection(url: url, key: key)
        } else {
            do {
                try await model.signIn(url: url, email: email, password: password)
                password = ""
                dismiss()   // back to More; does nothing on the first screen
            } catch {
                message = error.localizedDescription
            }
        }
        busy = false
    }

    private func reset() async {
        busy = true
        do {
            try await SignInFlow(server: url).sendPasswordReset(email: email)
            message = "If that account exists, a reset email is on its way."
        } catch {
            message = error.localizedDescription
        }
        busy = false
    }
}

/// Signed-in phones and the Siri / Google Home keys. Each can be revoked.
struct DevicesView: View {
    @Environment(AppModel.self) private var model
    @State private var devices: [Device] = []
    @State private var newKey: String?
    @State private var copied = false

    var body: some View {
        List {
            Section {
                ForEach(devices) { device in row(device) }
            } footer: {
                Text("Revoking takes effect straight away.")
            }

            Section {
                Button("New Siri key") { Task { await create("Siri") } }
                Button("New Google Home key") { Task { await create("Google Home") } }
                if let newKey {
                    Text(newKey).font(.system(size: 12, design: .monospaced)).textSelection(.enabled)
                    Button(copied ? "Copied" : "Copy key") { UIPasteboard.general.string = newKey; copied = true }
                }
            } footer: {
                Text(newKey == nil ? "These keys can only add to-dos." : "Copy the key now. It is not shown again.")
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Devices")
        .task { await load() }
        .refreshable { await load() }
        .errorBanner()
    }

    private func row(_ device: Device) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(device.name)
                Text("\(device.isPhone ? "Full access" : "Can only add to-dos") · last used \(device.lastUsedDay)").font(.caption).foregroundStyle(Theme.dim)
            }
            Spacer()
            if device.isThisPhone {
                Text("This phone").font(.caption).foregroundStyle(Theme.dim)
            } else {
                Button("Revoke", role: .destructive) { Task { await revoke(device) } }.buttonStyle(.borderless)
            }
        }
    }

    private func load() async {
        do { devices = try await model.api?.devices() ?? [] } catch { model.report(error) }
    }

    private func create(_ name: String) async {
        do {
            newKey = try await model.api?.createAutomationKey(name: name)
            copied = false
        } catch { model.report(error) }
        await load()
    }

    private func revoke(_ device: Device) async {
        do { try await model.api?.revokeDevice(id: device.id) } catch { model.report(error) }
        await load()
    }
}
