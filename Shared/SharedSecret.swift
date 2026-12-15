import Foundation
import Security
import CryptoKit

/// A random secret stored in the iCloud Keychain (synchronizable item).
/// The Mac creates it; every device signed in with the same Apple ID receives it,
/// so an iPhone can prove it belongs to the same account without typing the PIN.
enum SharedSecret {
    private static let service = "app.rem0use.shared-secret"
    private static let account = "same-apple-id"

    private static var baseQuery: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account,
         kSecAttrSynchronizable as String: kCFBooleanTrue as Any,
         kSecUseDataProtectionKeychain as String: true]
    }

    /// The secret if it is already in the keychain (iPhone side: nil until iCloud has synced it).
    static func read() -> String? {
        var q = baseQuery
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess,
              let data = out as? Data, let s = String(data: data, encoding: .utf8), !s.isEmpty else { return nil }
        return s
    }

    /// Status of the last failed keychain write (e.g. -34018 = missing keychain entitlement).
    nonisolated(unsafe) static var lastError: OSStatus = errSecSuccess

    /// Mac side: reuse the existing secret or create and store a new one.
    static func readOrCreate() -> String? {
        if let s = read() { return s }
        var bytes = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else { return nil }
        let secret = bytes.map { String(format: "%02x", $0) }.joined()
        var q = baseQuery
        q[kSecValueData as String] = Data(secret.utf8)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        let status = SecItemAdd(q as CFDictionary, nil)
        lastError = status
        return status == errSecSuccess ? secret : nil
    }

    /// Short public fingerprint, to compare by eye what the Mac and the iPhone each hold.
    static func fingerprint(_ s: String?) -> String {
        guard let s else { return "—" }
        return SHA256.hash(data: Data(s.utf8)).prefix(2).map { String(format: "%02x", $0) }.joined()
    }

    /// Constant-time comparison.
    static func matches(_ a: String, _ b: String) -> Bool {
        let x = Array(a.utf8), y = Array(b.utf8)
        guard x.count == y.count else { return false }
        return zip(x, y).reduce(0) { $0 | ($1.0 ^ $1.1) } == 0
    }
}

/// iPhone side: the per-Mac token the Mac handed out after the first PIN connection (stays on this device only).
enum TrustStore {
    private static func query(_ mac: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "app.rem0use.trusted-mac",
         kSecAttrAccount as String: mac]
    }

    static func token(for mac: String) -> String? {
        var q = query(mac)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess,
              let d = out as? Data, let s = String(data: d, encoding: .utf8) else { return nil }
        return s
    }

    static func save(_ token: String, for mac: String) {
        SecItemDelete(query(mac) as CFDictionary)
        var q = query(mac)
        q[kSecValueData as String] = Data(token.utf8)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(q as CFDictionary, nil)
    }

    static func forget(_ mac: String) { SecItemDelete(query(mac) as CFDictionary) }
}
