//
//  ServerConfigTests.swift
//  NoteMindTests
//
//  Created by BitFuse on 29/12/2026.
//

import Foundation
import Testing

@testable import NoteMind

struct ServerConfigTests {

    @Test("An address with https works everywhere")
    func https() {
        let config = ServerConfig.parse(" https://example.com/notemind ", allowsHTTP: false)
        #expect(config.baseURL?.absoluteString == "https://example.com/notemind")
    }

    @Test("Plain http works only where it is allowed")
    func http() {
        #expect(ServerConfig.parse("http://127.0.0.1:8018", allowsHTTP: true).isConfigured)
        #expect(!ServerConfig.parse("http://127.0.0.1:8018", allowsHTTP: false).isConfigured)
    }

    /// "https:" is what is left of an address when the slashes in the .xcconfig start a comment.
    @Test("No address, or a broken one, means no server", arguments: [nil, "", "  ", "https:", "example.com", "ftp://x.y"])
    func noServer(address: String?) {
        #expect(ServerConfig.parse(address, allowsHTTP: true) == .none)
    }
}
