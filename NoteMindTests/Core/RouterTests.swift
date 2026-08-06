//
//  RouterTests.swift
//  NoteMindTests
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation
import Testing

@testable import NoteMind

@MainActor
struct RouterTests {

    @Test("A new router starts at the root with nothing presented")
    func startsEmpty() {
        let router = Router()
        #expect(router.path.isEmpty)
        #expect(router.presentedSheet == nil)
    }

    @Test("Pushing appends the route to the path")
    func pushAppends() {
        let router = Router()
        let id = UUID()

        router.push(.noteDetail(noteID: id))
        router.push(.noteEditor(noteID: id))

        #expect(router.path == [.noteDetail(noteID: id), .noteEditor(noteID: id)])
    }

    @Test("Popping removes only the last route")
    func popRemovesLast() {
        let id = UUID()
        let router = Router(path: [.noteDetail(noteID: id), .noteEditor(noteID: id)])

        router.pop()

        #expect(router.path == [.noteDetail(noteID: id)])
    }

    @Test("Popping an empty path is a no-op rather than a crash")
    func popOnEmptyPathIsSafe() {
        let router = Router()
        router.pop()
        #expect(router.path.isEmpty)
    }

    @Test("Popping to root clears the whole path")
    func popToRootClearsPath() {
        let router = Router(path: [.noteEditor(noteID: nil), .noteDetail(noteID: UUID())])

        router.popToRoot()

        #expect(router.path.isEmpty)
    }

    @Test("Presenting and dismissing a sheet toggles the presented route")
    func sheetPresentation() {
        let router = Router()
        let id = UUID()

        router.present(.askNote(noteID: id))
        #expect(router.presentedSheet == .askNote(noteID: id))

        router.dismissSheet()
        #expect(router.presentedSheet == nil)
    }
}
