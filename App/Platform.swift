import Foundation
import Security
import UIKit

enum Paths {
    static let support: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Talker", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    static let caches: URL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
    static var stateFile: URL { support.appendingPathComponent("talker.json") }
}

enum Pref {
    static let model = "tk.model"
    static let webSearch = "tk.webSearch"
    static let workspace = "tk.workspace"
    static let keyHeader = "tk.keyHeader"
    static let seenWelcome = "tk.seenWelcome"

    static var d: UserDefaults { .standard }

    static func register() {
        d.register(defaults: [model: ClaudeModel.default, webSearch: true, workspace: "", keyHeader: false])
    }
}

/// The Claude API key lives in the Keychain, on this device only.
enum Keychain {
    static let service = "com.cobradarsh.talker"
    static let claudeKey = "claude-api-key"

    static func set(_ value: String?, for account: String) {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
        SecItemDelete(base as CFDictionary)
        guard let v = value, !v.isEmpty, let data = v.data(using: .utf8) else { return }
        var add = base
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(add as CFDictionary, nil)
    }

    static func get(_ account: String) -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: account, kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
}

enum Haptic {
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func soft() { UIImpactFeedbackGenerator(style: .soft).impactOccurred() }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func warn() { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
}

/// The dating apps a copied line can be taken to.
enum DatingApp {
    static func url(for app: String) -> URL? {
        switch app {
        case "Hinge": return URL(string: "hinge://")
        case "Bumble": return URL(string: "bumble://")
        case "Tinder": return URL(string: "tinder://")
        default: return nil
        }
    }

    static func open(_ app: String) {
        guard let u = url(for: app) else { return }
        UIApplication.shared.open(u, options: [:], completionHandler: nil)
    }
}
