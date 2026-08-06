//
//  Tag.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation

/// A label attached to notes. Plain, `Sendable` value type — the SwiftData
/// counterpart is `TagEntity`, and `TagMapper` converts between the two.
struct Tag: Identifiable, Sendable, Equatable, Hashable {
    let id: UUID
    var name: String
    var colorHex: String

    init(id: UUID = UUID(), name: String, colorHex: String) {
        self.id = id
        self.name = name
        self.colorHex = colorHex
    }
}
