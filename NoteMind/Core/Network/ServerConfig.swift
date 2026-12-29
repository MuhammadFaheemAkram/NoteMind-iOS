//
//  ServerConfig.swift
//  NoteMind
//
//  Created by BitFuse on 29/12/2026.
//

import Foundation

/// Where the NoteMind server is. The address comes from `Config/Local.xcconfig`, which is not
/// committed, so a fresh clone has no server and the app works without one.
struct ServerConfig: Sendable, Equatable {

    let baseURL: URL?

    static let none = ServerConfig(baseURL: nil)

    var isConfigured: Bool { baseURL != nil }

    /// - Parameter allowsHTTP: only for a server on your own computer, in a debug build.
    ///   Anywhere else the notes and the password would travel unprotected.
    static func parse(_ address: String?, allowsHTTP: Bool) -> ServerConfig {
        guard
            let address, !address.isBlank,
            let url = URL(string: address.trimmed),
            url.host()?.isEmpty == false,
            url.scheme == "https" || (allowsHTTP && url.scheme == "http")
        else { return .none }
        return ServerConfig(baseURL: url)
    }

    static func fromBundle(_ bundle: Bundle = .main) -> ServerConfig {
        #if DEBUG
        let allowsHTTP = true
        #else
        let allowsHTTP = false
        #endif
        let address = bundle.object(forInfoDictionaryKey: "NoteMindServerURL") as? String
        return parse(address, allowsHTTP: allowsHTTP)
    }
}
