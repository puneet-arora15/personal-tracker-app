import XCTest
@testable import TrackerCore

final class SignInTests: XCTestCase {
    let t = MockTransport()
    let server = "https://tracker.example.com"

    /// Routes by the end of the URL path; anything else is a 404.
    func respond(_ routes: [String: (Int, String)]) {
        t.handler = { r in routes.first { r.url!.path.hasSuffix($0.key) }?.value ?? (404, #"{"error":"no route"}"#) }
    }
    let happy = [
        "/session/config": (200, #"{"firebaseApiKey":"web"}"#),
        "accounts:signInWithPassword": (200, #"{"idToken":"id-token","localId":"u"}"#),
        "/api/session": (201, #"{"key":"trk_1","device":{"id":1,"name":"iPhone","kind":"phone"}}"#),
    ]
    func message(_ body: () async throws -> Void) async -> String? {
        do { try await body(); return nil } catch { return error.localizedDescription }
    }

    func testSwapsAFirebaseSignInForAPhoneKey() async throws {
        respond(happy)
        let key = try await SignInFlow(server: " \(server)/ ", transport: t).signIn(email: " me@example.com ", password: "pw-secret", deviceName: "iPhone")
        XCTAssertEqual(key, "trk_1")
        XCTAssertEqual(t.requests.map { $0.url!.host! }, ["tracker.example.com", "identitytoolkit.googleapis.com", "tracker.example.com"])
        XCTAssertEqual(t.requests[1].url!.absoluteString, "https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=web")
        XCTAssertEqual(t.bodyJSON(t.requests[1])["email"] as? String, "me@example.com")
        XCTAssertEqual(t.bodyJSON()["idToken"] as? String, "id-token")
        XCTAssertEqual(t.bodyJSON()["deviceName"] as? String, "iPhone")
        for r in t.requests { XCTAssertNil(r.value(forHTTPHeaderField: "Authorization")) }
        // The tracker server never sees the password.
        for r in t.requests where r.url!.host == "tracker.example.com" {
            XCTAssertFalse(String(decoding: r.httpBody ?? Data(), as: UTF8.self).contains("pw-secret"))
        }
    }

    func testRefusesUnsafeAddressesBeforeSendingAnything() {
        for bad in ["http://tracker.example.com", "tracker.example.com", "ftp://x.com", "", "https://"] {
            XCTAssertThrowsError(try SignInFlow(server: bad, transport: t), bad)
        }
        XCTAssertTrue(t.requests.isEmpty)
        XCTAssertEqual(try checkedServerAddress("http://localhost:3001/"), "http://localhost:3001")
    }

    func testFirebaseErrorsAreReadable() async {
        let expected = [
            "INVALID_LOGIN_CREDENTIALS": "Wrong email or password",
            "TOO_MANY_ATTEMPTS_TRY_LATER : Access temporarily disabled": "Too many attempts. Wait a while, or reset your password.",
            "SOMETHING_NEW": "Firebase error (SOMETHING_NEW)",
        ]
        for (code, text) in expected {
            var routes = happy
            routes["accounts:signInWithPassword"] = (400, #"{"error":{"code":400,"message":"\#(code)"}}"#)
            respond(routes)
            let shown = await message { _ = try await SignInFlow(server: server, transport: t).signIn(email: "e", password: "p", deviceName: "d") }
            XCTAssertEqual(shown, text)
        }
        XCTAssertFalse(t.requests.contains { $0.url!.path == "/api/session" })
    }

    func testServerRefusalsArePassedThrough() async {
        var routes = happy
        routes["/api/session"] = (403, #"{"error":"This account cannot use this tracker"}"#)
        respond(routes)
        var shown = await message { _ = try await SignInFlow(server: server, transport: t).signIn(email: "e", password: "p", deviceName: "d") }
        XCTAssertEqual(shown, "This account cannot use this tracker")
        respond(["/session/config": (503, #"{"error":"Sign-in is not set up on the server"}"#)])
        shown = await message { try await SignInFlow(server: server, transport: t).sendPasswordReset(email: "e") }
        XCTAssertEqual(shown, "Sign-in is not set up on the server")
    }

    func testPasswordReset() async throws {
        respond(["/session/config": happy["/session/config"]!, "accounts:sendOobCode": (200, #"{"email":"e"}"#)])
        try await SignInFlow(server: server, transport: t).sendPasswordReset(email: "e")
        XCTAssertEqual(t.bodyJSON()["requestType"] as? String, "PASSWORD_RESET")
    }

    func testSignOutTreatsAnAlreadyRevokedKeyAsDone() async throws {
        let api = TrackerAPI(baseURL: server, apiKey: "trk_1", transport: t)!
        respond(["/api/session": (401, #"{"error":"Unauthorized"}"#)])
        try await api.signOut()
        XCTAssertEqual(t.last.httpMethod, "DELETE")
        respond(["/api/session": (502, "<html>")])
        let shown = await message { try await api.signOut() }
        XCTAssertNotNil(shown)
    }

    func testOnlyA401MeansTheKeyWasRejected() {
        XCTAssertTrue(APIError.server("Unauthorized", status: 401).isUnauthorized)
        for e in [APIError.server("x", status: 403), .server("x", status: 500), .unreachable, .timeout] { XCTAssertFalse(e.isUnauthorized) }
    }
}
