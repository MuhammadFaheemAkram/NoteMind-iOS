//
//  LanguageAssets.swift
//  NoteMindTests
//
//  Created by BitFuse on 29/12/2026.
//

import NaturalLanguage

/// The engine on the device needs Apple's word classes and lemmas. The simulators of iOS 27
/// come without them (`NLTagger` calls every word "OtherWord"), real devices and older
/// simulators have them. Tests that can't work without them are skipped there, not changed.
enum LanguageAssets {
    static let areInstalled = NLTagger
        .availableTagSchemes(for: .word, language: .english)
        .contains(.lexicalClass)
}
