// Licensed under GPL-3.0. See LICENSE.
//
//  ArcCookieImporter.swift
//  Nook
//
//  Copies Arc's (Chromium) cookies into WebKit so sites stay signed in.
//  Chromium encrypts values with AES-128-CBC; the key is PBKDF2 of the
//  "Arc Safe Storage" Keychain password, which macOS asks the user to allow.
//

import Foundation
import WebKit
import SQLite3
import CommonCrypto
import Security

enum ArcCookieImporter {
    struct Result {
        let imported: Int
        let skipped: Int
    }

    enum ImportError: LocalizedError {
        case noArcData, keychainDenied, database(String)
        var errorDescription: String? {
            switch self {
            case .noArcData: return "Couldn't find Arc's cookies on this Mac."
            case .keychainDenied: return "Access to Arc's Keychain item was denied."
            case .database(let message): return "Couldn't read Arc's cookies: \(message)"
            }
        }
    }

    private static var userData: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Arc/User Data")
    }

    /// Every Arc profile's cookie database.
    private static func cookieFiles() -> [URL] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: userData.path)) ?? []
        return names.filter { $0 == "Default" || $0.hasPrefix("Profile ") }
            .map { userData.appendingPathComponent($0).appendingPathComponent("Cookies") }
            .filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    static func importCookies(into stores: [WKWebsiteDataStore]) async throws -> Result {
        let files = cookieFiles()
        guard !files.isEmpty else { throw ImportError.noArcData }
        let key = try decryptionKey()

        var cookies: [HTTPCookie] = []
        var skipped = 0
        for file in files {
            let (found, failed) = try readCookies(at: file, key: key)
            cookies += found
            skipped += failed
        }
        for store in stores {
            for cookie in cookies {
                await store.httpCookieStore.setCookie(cookie)
            }
        }
        return Result(imported: cookies.count, skipped: skipped)
    }

    // MARK: - Key

    private static func decryptionKey() throws -> Data {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "Arc Safe Storage",
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let password = item as? Data else { throw ImportError.keychainDenied }

        let salt = Data("saltysalt".utf8)
        var key = Data(count: kCCKeySizeAES128)
        let status = key.withUnsafeMutableBytes { keyBytes in
            password.withUnsafeBytes { passwordBytes in
                salt.withUnsafeBytes { saltBytes in
                    CCKeyDerivationPBKDF(
                        CCPBKDFAlgorithm(kCCPBKDF2),
                        passwordBytes.baseAddress?.assumingMemoryBound(to: Int8.self), password.count,
                        saltBytes.baseAddress?.assumingMemoryBound(to: UInt8.self), salt.count,
                        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA1), 1003,
                        keyBytes.baseAddress?.assumingMemoryBound(to: UInt8.self), kCCKeySizeAES128)
                }
            }
        }
        guard status == kCCSuccess else { throw ImportError.keychainDenied }
        return key
    }

    private static func decrypt(_ blob: Data, key: Data, stripsHostHash: Bool) -> String? {
        guard blob.count > 3, blob.prefix(3) == Data("v10".utf8) else { return nil }
        let cipher = blob.dropFirst(3)
        let iv = Data(repeating: 0x20, count: kCCBlockSizeAES128)
        var out = Data(count: cipher.count + kCCBlockSizeAES128)
        var outLength = 0
        let outCapacity = out.count
        let status = out.withUnsafeMutableBytes { outBytes in
            cipher.withUnsafeBytes { cipherBytes in
                key.withUnsafeBytes { keyBytes in
                    iv.withUnsafeBytes { ivBytes in
                        CCCrypt(CCOperation(kCCDecrypt), CCAlgorithm(kCCAlgorithmAES), CCOptions(kCCOptionPKCS7Padding),
                                keyBytes.baseAddress, key.count, ivBytes.baseAddress,
                                cipherBytes.baseAddress, cipher.count,
                                outBytes.baseAddress, outCapacity, &outLength)
                    }
                }
            }
        }
        guard status == kCCSuccess else { return nil }
        var plain = out.prefix(outLength)
        // Database version 24+ prefixes the value with SHA-256 of the cookie's host.
        if stripsHostHash { plain = plain.dropFirst(32) }
        return String(data: plain, encoding: .utf8)
    }

    // MARK: - Database

    private static func readCookies(at file: URL, key: Data) throws -> ([HTTPCookie], Int) {
        // Arc keeps the file locked while running; immutable mode reads it anyway.
        var db: OpaquePointer?
        let uri = "file:\(file.path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? file.path)?immutable=1"
        guard sqlite3_open_v2(uri, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil) == SQLITE_OK else {
            throw ImportError.database(String(cString: sqlite3_errmsg(db)))
        }
        defer { sqlite3_close(db) }

        var version = 0
        var statement: OpaquePointer?
        if sqlite3_prepare_v2(db, "SELECT value FROM meta WHERE key='version'", -1, &statement, nil) == SQLITE_OK,
           sqlite3_step(statement) == SQLITE_ROW {
            version = Int(String(cString: sqlite3_column_text(statement, 0))) ?? 0
        }
        sqlite3_finalize(statement)

        let sql = "SELECT host_key, name, value, encrypted_value, path, expires_utc, is_secure, is_httponly, samesite FROM cookies"
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else {
            throw ImportError.database(String(cString: sqlite3_errmsg(db)))
        }
        defer { sqlite3_finalize(statement) }

        var cookies: [HTTPCookie] = []
        var skipped = 0
        while sqlite3_step(statement) == SQLITE_ROW {
            func text(_ i: Int32) -> String { sqlite3_column_text(statement, i).map { String(cString: $0) } ?? "" }
            let host = text(0)
            var value = text(2)
            if value.isEmpty, let bytes = sqlite3_column_blob(statement, 3) {
                let blob = Data(bytes: bytes, count: Int(sqlite3_column_bytes(statement, 3)))
                guard let decrypted = decrypt(blob, key: key, stripsHostHash: version >= 24) else { skipped += 1; continue }
                value = decrypted
            }

            var properties: [HTTPCookiePropertyKey: Any] = [
                .domain: host, .name: text(1), .value: value, .path: text(4),
            ]
            // Chromium time: microseconds since 1601. Zero means a session cookie.
            let expires = sqlite3_column_int64(statement, 5)
            if expires > 0 {
                let date = Date(timeIntervalSince1970: Double(expires) / 1_000_000 - 11_644_473_600)
                guard date > Date() else { continue }
                properties[.expires] = date
            }
            if sqlite3_column_int(statement, 6) != 0 { properties[.secure] = "TRUE" }
            if sqlite3_column_int(statement, 7) != 0 { properties[HTTPCookiePropertyKey("HttpOnly")] = "TRUE" }
            switch sqlite3_column_int(statement, 8) {
            case 1: properties[.sameSitePolicy] = HTTPCookieStringPolicy.sameSiteLax.rawValue
            case 2: properties[.sameSitePolicy] = HTTPCookieStringPolicy.sameSiteStrict.rawValue
            default: break
            }
            if let cookie = HTTPCookie(properties: properties) { cookies.append(cookie) } else { skipped += 1 }
        }
        return (cookies, skipped)
    }
}
