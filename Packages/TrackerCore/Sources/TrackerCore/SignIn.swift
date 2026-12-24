import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum SignInError: Error, LocalizedError, Equatable {
    case address(String)
    case firebase(String)

    public var errorDescription: String? {
        switch self {
        case .address(let m), .firebase(let m): return m
        }
    }
}

/// The server address as typed, trimmed. Must be https, except on this machine (tests).
public func checkedServerAddress(_ text: String) throws -> String {
    var s = text.trimmingCharacters(in: .whitespacesAndNewlines)
    while s.hasSuffix("/") { s.removeLast() }
    guard let url = URL(string: s), let host = url.host, !host.isEmpty else { throw SignInError.address("Enter the server address") }
    let local = host == "localhost" || host == "127.0.0.1"
    guard url.scheme == "https" || (url.scheme == "http" && local) else { throw SignInError.address("The server address must start with https://") }
    return s
}

/// Email and password sign-in through Firebase Authentication's REST API.
///
/// Firebase is needed only for the moment of signing in: the tracker server swaps the ID token for this
/// phone's own key. That is why the Firebase SDK isn't a dependency.
public struct FirebaseSignIn: Sendable {
    public static let defaultBase = "https://identitytoolkit.googleapis.com/v1"
    let webAPIKey: String
    let base: String
    let transport: Transport

    public init(webAPIKey: String, base: String = FirebaseSignIn.defaultBase, transport: Transport = URLSessionTransport()) {
        self.webAPIKey = webAPIKey
        self.base = base
        self.transport = transport
    }

    /// Returns a Firebase ID token.
    public func signIn(email: String, password: String) async throws -> String {
        let r = try await post("signInWithPassword", ["email": email, "password": password, "returnSecureToken": true])
        guard let token = r["idToken"] as? String else { throw SignInError.firebase("Sign-in failed") }
        return token
    }

    public func sendPasswordReset(email: String) async throws {
        _ = try await post("sendOobCode", ["requestType": "PASSWORD_RESET", "email": email])
    }

    private func post(_ method: String, _ body: [String: Any]) async throws -> [String: Any] {
        guard var comps = URLComponents(string: "\(base)/accounts:\(method)") else { throw APIError.unexpectedResponse }
        comps.queryItems = [URLQueryItem(name: "key", value: webAPIKey)]
        guard let url = comps.url else { throw APIError.unexpectedResponse }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, http): (Data, HTTPURLResponse)
        do { (data, http) = try await transport.send(req) } catch APIError.unreachable { throw SignInError.firebase("Cannot reach Firebase") }
        let json = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        if http.statusCode == 200 { return json }
        let code = (json["error"] as? [String: Any])?["message"] as? String
        throw SignInError.firebase(FirebaseSignIn.message(code ?? "HTTP \(http.statusCode)"))
    }

    /// Firebase sends a code, sometimes followed by " : details".
    static func message(_ raw: String) -> String {
        switch raw.split(separator: " ").first.map(String.init) ?? "" {
        case "INVALID_LOGIN_CREDENTIALS", "INVALID_PASSWORD", "EMAIL_NOT_FOUND": return "Wrong email or password"
        case "INVALID_EMAIL", "MISSING_EMAIL": return "Enter a valid email"
        case "MISSING_PASSWORD": return "Enter your password"
        case "TOO_MANY_ATTEMPTS_TRY_LATER": return "Too many attempts. Wait a while, or reset your password."
        case "USER_DISABLED": return "This account is disabled"
        default: return "Firebase error (\(raw))"
        }
    }
}

/// Signs this phone in: server → Firebase settings, Firebase → ID token, server → this phone's own key.
public struct SignInFlow: Sendable {
    public let server: String
    let firebaseBase: String
    let transport: Transport

    /// Throws when the address isn't a safe one, before anything is sent.
    public init(server: String, firebaseBase: String = FirebaseSignIn.defaultBase, transport: Transport = URLSessionTransport()) throws {
        self.server = try checkedServerAddress(server)
        self.firebaseBase = firebaseBase
        self.transport = transport
    }

    private func signedOutAPI() throws -> TrackerAPI {
        guard let url = URL(string: server) else { throw APIError.unexpectedResponse }
        return TrackerAPI(signedOut: url, transport: transport)
    }

    private func firebase() async throws -> FirebaseSignIn {
        struct Config: Decodable { var firebaseApiKey: String }
        let c = try await signedOutAPI().call(Config.self, "GET", "/session/config")
        return FirebaseSignIn(webAPIKey: c.firebaseApiKey, base: firebaseBase, transport: transport)
    }

    /// Returns the phone's key. The password goes to Firebase only, never to the tracker server.
    public func signIn(email: String, password: String, deviceName: String) async throws -> String {
        struct R: Decodable { var key: String }
        let token = try await firebase().signIn(email: email.trimmingCharacters(in: .whitespacesAndNewlines), password: password)
        return try await signedOutAPI().call(R.self, "POST", "/session", body: ["idToken": token, "deviceName": deviceName]).key
    }

    public func sendPasswordReset(email: String) async throws {
        try await firebase().sendPasswordReset(email: email.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}

/// A signed-in phone, or a key for Siri or Google Home.
public struct Device: Codable, Identifiable, Equatable, Sendable {
    public var id: Int
    public var name: String
    public var kind: String
    public var lastUsedAt: String   // ISO 8601
    public var current: Bool?

    public var isPhone: Bool { kind == "phone" }
    public var isThisPhone: Bool { current == true }
    public var lastUsedDay: String { String(lastUsedAt.prefix(10)) }
}

extension TrackerAPI {
    public func devices() async throws -> [Device] { try await call([Device].self, "GET", "/devices") }

    /// A key that can only add to-dos. The server shows it once.
    public func createAutomationKey(name: String) async throws -> String {
        struct R: Decodable { var key: String }
        return try await call(R.self, "POST", "/devices", body: ["name": name]).key
    }

    public func revokeDevice(id: Int) async throws { try await send("DELETE", "/devices/\(id)") }

    /// Revokes this phone's key. Succeeds when the server has already revoked it.
    public func signOut() async throws {
        do { try await send("DELETE", "/session") } catch let e as APIError where e.isUnauthorized {}
    }
}
