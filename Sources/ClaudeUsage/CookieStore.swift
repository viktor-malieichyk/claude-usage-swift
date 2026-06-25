import Foundation
import Security
import SQLite3
import CommonCrypto

enum CookieError: LocalizedError {
    case dbNotFound(String)
    case dbOpenFailed(Int32)
    case keychainError(OSStatus)
    case pbkdf2Failed(Int32)
    case decryptFailed(Int32)

    var errorDescription: String? {
        switch self {
        case .dbNotFound(let p):  return "Cookie DB not found: \(p)"
        case .dbOpenFailed(let c): return "SQLite open failed: \(c)"
        case .keychainError(let s): return "Keychain error: \(s)"
        case .pbkdf2Failed(let c): return "PBKDF2 failed: \(c)"
        case .decryptFailed(let c): return "AES decrypt failed: \(c)"
        }
    }
}

struct CookieStore {
    static func loadClaude() throws -> [String: String] {
        let key = try deriveKey()
        let dbPath = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Claude/Cookies")
            .path
        guard FileManager.default.fileExists(atPath: dbPath) else {
            throw CookieError.dbNotFound(dbPath)
        }
        return try readDB(at: dbPath, key: key)
    }

    // MARK: - Keychain + PBKDF2

    private static func deriveKey() throws -> Data {
        let query: [String: Any] = [
            kSecClass as String:       kSecClassGenericPassword,
            kSecAttrService as String: "Claude Safe Storage",
            kSecReturnData as String:  true,
            kSecMatchLimit as String:  kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let passwordData = item as? Data else {
            throw CookieError.keychainError(status)
        }

        let salt = Array("saltysalt".utf8)
        var derived = [UInt8](repeating: 0, count: 16)
        let rc = passwordData.withUnsafeBytes { pwPtr -> Int32 in
            CCKeyDerivationPBKDF(
                CCPBKDFAlgorithm(kCCPBKDF2),
                pwPtr.baseAddress?.assumingMemoryBound(to: Int8.self),
                passwordData.count,
                salt, salt.count,
                CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA1),
                1003,
                &derived, 16
            )
        }
        guard rc == kCCSuccess else { throw CookieError.pbkdf2Failed(rc) }
        return Data(derived)
    }

    // MARK: - SQLite

    private static func readDB(at path: String, key: Data) throws -> [String: String] {
        var db: OpaquePointer?
        let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX
        guard sqlite3_open_v2(path, &db, flags, nil) == SQLITE_OK else {
            throw CookieError.dbOpenFailed(sqlite3_errcode(db))
        }
        defer { sqlite3_close(db) }

        var stmt: OpaquePointer?
        let sql = "SELECT name, encrypted_value FROM cookies WHERE host_key LIKE '%claude%'"
        sqlite3_prepare_v2(db, sql, -1, &stmt, nil)
        defer { sqlite3_finalize(stmt) }

        var cookies: [String: String] = [:]
        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let namePtr = sqlite3_column_text(stmt, 0) else { continue }
            let name = String(cString: namePtr)
            let byteCount = Int(sqlite3_column_bytes(stmt, 1))
            guard byteCount > 0, let blob = sqlite3_column_blob(stmt, 1) else { continue }
            let enc = Data(bytes: blob, count: byteCount)
            if let value = try? decrypt(enc, key: key) {
                cookies[name] = value
            }
        }
        return cookies
    }

    // MARK: - AES-128-CBC
    // Cookie format: b"v10" + IV(16) + ciphertext
    // Plaintext format: random_nonce(16) + actual_value

    private static func decrypt(_ data: Data, key: Data) throws -> String {
        guard data.count > 19, data.prefix(3) == Data("v10".utf8) else {
            return String(data: data, encoding: .utf8) ?? ""
        }
        let iv         = data[3..<19]
        let ciphertext = data[19...]
        let outSize    = ciphertext.count + kCCBlockSizeAES128

        var output  = [UInt8](repeating: 0, count: outSize)
        var moved   = 0

        let rc = key.withUnsafeBytes { keyPtr in
            iv.withUnsafeBytes { ivPtr in
                ciphertext.withUnsafeBytes { ctPtr in
                    CCCrypt(
                        CCOperation(kCCDecrypt),
                        CCAlgorithm(kCCAlgorithmAES128),
                        CCOptions(kCCOptionPKCS7Padding),
                        keyPtr.baseAddress, 16,
                        ivPtr.baseAddress,
                        ctPtr.baseAddress, ciphertext.count,
                        &output, outSize,
                        &moved
                    )
                }
            }
        }
        guard rc == kCCSuccess else { throw CookieError.decryptFailed(rc) }
        guard moved > 16 else { return "" }
        return String(bytes: output[16..<moved], encoding: .utf8) ?? ""
    }
}
