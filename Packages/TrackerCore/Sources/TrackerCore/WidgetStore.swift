import Foundation
#if canImport(Security)
import Security
#endif

/// A place that both the app and its widget can open.
public protocol WidgetStorage: Sendable {
    func read(_ name: String) -> Data?
    func write(_ data: Data, to name: String) -> Bool
    func remove(_ name: String)
}

/// How the app hands its schedule to the widget, and learns that the widget has read it.
public struct WidgetStore: Sendable {
    /// The widget's `kind`, by which the app finds and reloads it.
    public static let kind = "now-next"
    private static let schedule = "widget-schedule.json"
    private static let drawn = "widget-drawn"

    private let storage: any WidgetStorage
    public init(_ storage: any WidgetStorage) { self.storage = storage }

    public func read() -> WidgetSchedule? {
        storage.read(Self.schedule).flatMap { try? JSONDecoder().decode(WidgetSchedule.self, from: $0) }
    }

    /// Returns whether the widget has something new to draw.
    public func write(_ schedule: WidgetSchedule) -> Bool {
        guard schedule != read(), let data = try? JSONEncoder().encode(schedule) else { return false }
        return storage.write(data, to: Self.schedule)
    }

    /// For signing out.
    public func clear() {
        storage.remove(Self.schedule)
        storage.remove(Self.drawn)
    }

    /// The widget calls this once it has read a schedule, which is the app's only proof that sharing works.
    public func markDrawn() { _ = storage.write(Data("yes".utf8), to: Self.drawn) }
    public var hasDrawn: Bool { storage.read(Self.drawn) != nil }
}

public struct FolderStorage: WidgetStorage {
    private let folder: URL
    public init(folder: URL) { self.folder = folder }
    public func read(_ name: String) -> Data? { try? Data(contentsOf: folder.appendingPathComponent(name)) }
    public func write(_ data: Data, to name: String) -> Bool {
        (try? data.write(to: folder.appendingPathComponent(name), options: .atomic)) != nil
    }
    public func remove(_ name: String) { try? FileManager.default.removeItem(at: folder.appendingPathComponent(name)) }
}

/// What a signing profile (embedded.mobileprovision) allows: a property list inside a signed wrapper.
/// Whatever signed the app chose these names, so they are read here and not assumed.
public struct SigningProfile: Equatable, Sendable {
    public var appGroups: [String] = []
    public var keychainGroups: [String] = []

    public init(_ data: Data) {
        guard let start = data.range(of: Data("<?xml".utf8))?.lowerBound,
              let end = data.range(of: Data("</plist>".utf8), in: start..<data.endIndex)?.upperBound,
              let plist = try? PropertyListSerialization.propertyList(from: data.subdata(in: start..<end), format: nil) as? [String: Any],
              let entitlements = plist["Entitlements"] as? [String: Any] else { return }
        appGroups = entitlements["com.apple.security.application-groups"] as? [String] ?? []
        keychainGroups = entitlements["keychain-access-groups"] as? [String] ?? []
    }

    /// A Keychain group the app and widget may both use, when the profile allows any group of the team ("TEAM.*").
    public var sharedKeychainGroup: String? {
        keychainGroups.first { $0.hasSuffix(".*") }.map { $0.dropLast() + "tracker.widget" }
    }
}

#if canImport(Security)
/// Stands in for the App Group when the app is signed by a tool that leaves App Groups out, as Sideloadly is reported
/// to do with a free Apple ID. It only ever holds the schedule: the phone's sign-in key stays in the app's own Keychain.
public struct KeychainStorage: WidgetStorage {
    private let group: String
    public init(group: String) { self.group = group }

    private func query(_ name: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "app.tracker.widget",
         kSecAttrAccount as String: name, kSecAttrAccessGroup as String: group]
    }

    public func read(_ name: String) -> Data? {
        var q = query(name)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        return SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess ? out as? Data : nil
    }

    public func write(_ data: Data, to name: String) -> Bool { save(data, to: name) == errSecSuccess }

    public func remove(_ name: String) { SecItemDelete(query(name) as CFDictionary) }

    /// 0 when this process may use the group; otherwise iOS's reason.
    public func check() -> OSStatus { save(Data("ok".utf8), to: "check") }

    /// "After first unlock", because the widget is drawn while the phone is locked.
    private func save(_ data: Data, to name: String) -> OSStatus {
        let updated = SecItemUpdate(query(name) as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        guard updated == errSecItemNotFound else { return updated }
        var add = query(name)
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(add as CFDictionary, nil)
    }
}

extension WidgetStore {
    /// nil when the app was signed in a way that lets it share nothing.
    public static var shared: WidgetStore? {
        let profile = SigningProfile.ofThisApp
        for id in profile.appGroups {
            if let folder = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id) { return WidgetStore(FolderStorage(folder: folder)) }
        }
        if let group = profile.sharedKeychainGroup, case let keychain = KeychainStorage(group: group), keychain.check() == errSecSuccess {
            return WidgetStore(keychain)
        }
        return nil
    }

    /// What this app was signed with, for the diagnose report.
    public static var sharingReport: String {
        let profile = SigningProfile.ofThisApp
        func list(_ names: [String]) -> String { names.isEmpty ? "NONE" : names.joined(separator: ", ") }
        let opens = profile.appGroups.contains { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) != nil }
        let keychain = profile.sharedKeychainGroup.map { "status \(KeychainStorage(group: $0).check()) (0 is OK)" } ?? "not allowed by the profile"
        return """
            App Groups in the signing profile: \(list(profile.appGroups)), opens: \(opens)
               Keychain groups in the profile: \(list(profile.keychainGroups))
               shared Keychain: \(keychain)
               widget has read the schedule: \(shared?.hasDrawn ?? false)
            """
    }
}

extension SigningProfile {
    static var ofThisApp: SigningProfile {
        SigningProfile((try? Data(contentsOf: Bundle.main.bundleURL.appendingPathComponent("embedded.mobileprovision"))) ?? Data())
    }
}
#endif
