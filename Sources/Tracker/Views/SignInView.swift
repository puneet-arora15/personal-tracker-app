import SwiftUI
import TrackerCore
import UIKit

/// Email and password sign-in: the first screen until this phone has its own key.
struct SignInView: View {
    private enum Field { case email, password }

    @Environment(AppModel.self) private var model
    @FocusState private var focus: Field?
    @State private var email = ""
    @State private var password = ""
    @State private var showPassword = false
    @State private var busy = false
    @State private var message: String?

    private var canSubmit: Bool { !busy && !email.isEmpty && !password.isEmpty }

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                header
                VStack(spacing: 14) {
                    emailField
                    passwordField
                    if let text = message ?? model.signInNotice {
                        Text(text).font(.footnote).foregroundStyle(Theme.amber).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    signInButton
                    Button("Forgot password?") { Task { await reset() } }
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(email.isEmpty ? Theme.dim : Theme.accent)
                        .disabled(busy || email.isEmpty)
                        .padding(.top, 4)
                }
                .card(padding: 20)
            }
            .frame(maxWidth: 440)
            .padding(.horizontal, 20)
            .padding(.top, 72)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .screenBackground()
    }

    private var header: some View {
        VStack(spacing: 10) {
            Image(systemName: "checkmark")
                .font(.system(size: 34, weight: .heavy))
                .foregroundStyle(.black)
                .frame(width: 76, height: 76)
                .background(Theme.accent, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .padding(.bottom, 8)
                .accessibilityHidden(true)
            Text("Tracker").font(.system(size: 32, weight: .bold, design: .rounded))
            Text("Sign in to pick up your day").font(.subheadline).foregroundStyle(Theme.dim)
        }
    }

    private var emailField: some View {
        field("envelope", .email) {
            TextField("Email", text: $email)
                .textContentType(.username)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.next)
                .focused($focus, equals: .email)
                .onSubmit { focus = .password }
        }
    }

    private var passwordField: some View {
        field("lock", .password) {
            Group {
                if showPassword { TextField("Password", text: $password) } else { SecureField("Password", text: $password) }
            }
            .textContentType(.password)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .submitLabel(.go)
            .focused($focus, equals: .password)
            .onSubmit { if canSubmit { Task { await submit() } } }
            Button { showPassword.toggle() } label: { Image(systemName: showPassword ? "eye.slash" : "eye").foregroundStyle(Theme.dim).frame(width: 36, height: 44) }
                .buttonStyle(PressableStyle())
                .accessibilityLabel(showPassword ? "Hide password" : "Show password")
        }
    }

    private var signInButton: some View {
        Button { Task { await submit() } } label: {
            if busy { ProgressView().tint(.black) } else { Text("Sign in") }
        }
        .buttonStyle(PrimaryButtonStyle())
        .disabled(!canSubmit)
    }

    /// An icon and an input in a rounded box that lights up while it has the keyboard.
    private func field<Content: View>(_ icon: String, _ id: Field, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).foregroundStyle(focus == id ? Theme.accent : Theme.dim).frame(width: 22)
            content()
        }
        .inputBox(focused: focus == id)
    }

    private func submit() async {
        focus = nil
        busy = true
        message = nil
        do {
            try await model.signIn(email: email, password: password)
            password = ""
        } catch {
            message = error.localizedDescription
        }
        busy = false
    }

    private func reset() async {
        busy = true
        do {
            try await SignInFlow(server: AppModel.server).sendPasswordReset(email: email)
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

    var body: some View {
        List {
            Section {
                ForEach(devices) { device in row(device) }
            } footer: {
                Text("Revoking takes effect straight away.")
            }
            .listRowBackground(Theme.card)

            Section {
                ActionRow(title: "New Siri key", icon: "plus") { await create("Siri"); return nil }
                ActionRow(title: "New Google Home key", icon: "plus") { await create("Google Home"); return nil }
                if let newKey {
                    Text(newKey).font(.system(size: 12, design: .monospaced)).textSelection(.enabled)
                    ActionRow(title: "Copy key", icon: "doc.on.doc") { UIPasteboard.general.string = newKey; return .done("Copied") }
                }
            } footer: {
                Text(newKey == nil ? "These keys can only add to-dos." : "Copy the key now. It is not shown again.")
            }
            .listRowBackground(Theme.card)
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Devices")
        .task { await load() }
        .refreshable { await load() }
        .errorBanner()
    }

    private func row(_ device: Device) -> some View {
        HStack(spacing: 14) {
            Image(systemName: device.isPhone ? "iphone" : "waveform").font(.title3).foregroundStyle(Theme.accent).frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(device.name).fontWeight(.medium)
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
        } catch { model.report(error) }
        await load()
    }

    private func revoke(_ device: Device) async {
        do { try await model.api?.revokeDevice(id: device.id) } catch { model.report(error) }
        await load()
    }
}
