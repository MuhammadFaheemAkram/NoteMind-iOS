//
//  Contract.swift
//  NoteMindTests
//
//  Created by BitFuse on 29/12/2026.
//

import Foundation

/// The files in `NoteMindTests/Contract`, recorded from the real server. They are a copy of
/// `contract/` in the API repository. Never edit them to make a test pass.
enum Contract {

    private final class Token {}

    private static let folder = Bundle(for: Token.self).resourceURL!.appending(path: "Contract")

    static func data(_ path: String) throws -> Data {
        try Data(contentsOf: folder.appending(path: path))
    }

    static func names(in directory: String) throws -> [String] {
        try FileManager.default
            .contentsOfDirectory(atPath: folder.appending(path: directory).path())
            .sorted()
    }

    static func object(_ data: Data) throws -> NSDictionary {
        try JSONSerialization.jsonObject(with: data) as? NSDictionary ?? [:]
    }

    /// Cut at every `size` bytes: in the middle of a line, and of a letter such as "پ".
    static func pieces(_ data: Data, size: Int) -> [Data] {
        stride(from: 0, to: data.count, by: size).map { data[$0..<min($0 + size, data.count)] }
    }
}
