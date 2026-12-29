//
//  TokenVault.swift
//  NoteMind
//
//  Created by BitFuse on 29/12/2026.
//

import Foundation
import Security

struct Tokens: Codable, Sendable, Equatable {
    let access: String
    let refresh: String
}

struct Login: Sendable, Equatable {
    let user: User
    let tokens: Tokens
}

/// Where the tokens are kept. A protocol, because the Keychain needs a signed app and the
/// tests on CI run in an unsigned one.
protocol TokenVault: Sendable {
    func read() throws -> Tokens?
    func write(_ tokens: Tokens) throws
    func clear()
}

struct KeychainTokenVault: TokenVault {

    var service = "BitFuse.NoteMind.login"

    private var query: [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: "tokens"]
    }

    func read() throws -> Tokens? {
        var result: CFTypeRef?
        let status = SecItemCopyMatching(
            query.merging([kSecReturnData: true, kSecMatchLimit: kSecMatchLimitOne]) { $1 } as CFDictionary,
            &result
        )
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else { throw Self.failure(status) }
        return try? JSONDecoder().decode(Tokens.self, from: data)
    }

    func write(_ tokens: Tokens) throws {
        let values: [CFString: Any] = [
            kSecValueData: try JSONEncoder().encode(tokens),
            // Stays on this device: not in a backup, and not in iCloud Keychain.
            kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        var status = SecItemUpdate(query as CFDictionary, values as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(query.merging(values) { $1 } as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw Self.failure(status) }
    }

    func clear() {
        SecItemDelete(query as CFDictionary)
    }

    private static func failure(_ status: OSStatus) -> AppError {
        .unknown("The Keychain of this device can't be used now (\(status)). Try again.")
    }
}
