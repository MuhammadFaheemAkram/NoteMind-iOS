//
//  TaskExtractorTests.swift
//  NoteMindTests
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation
import Testing

@testable import NoteMind

struct TaskExtractorTests {

    private let extractor = TaskExtractor()

    // MARK: - Checkbox lines

    @Test("Unchecked checkbox lines become tasks")
    func extractsCheckboxLines() {
        let body = """
        - [ ] Buy milk
        - [ ] Renew the domain
        """

        #expect(extractor.extractTasks(from: body) == ["Buy milk", "Renew the domain"])
    }

    @Test("Checked items are skipped — the writer already did them")
    func skipsCheckedItems() {
        let body = """
        - [x] Book the room
        - [ ] Send the agenda
        """

        #expect(extractor.extractTasks(from: body) == ["Send the agenda"])
    }

    @Test("A checkbox line is a task even when its text isn't imperative")
    func checkboxOverridesActionability() {
        #expect(extractor.extractTasks(from: "- [ ] The quarterly numbers") == ["The quarterly numbers"])
    }

    // MARK: - Marker words

    @Test("TODO markers are recognised and stripped")
    func extractsTodoMarkers() {
        let body = "TODO: write the migration note"

        #expect(extractor.extractTasks(from: body) == ["Write the migration note"])
    }

    @Test("A TODO in the middle of a line is still found")
    func findsMarkerMidLine() {
        let body = "We agreed to ship the editor this week. TODO: write the migration note."

        #expect(extractor.extractTasks(from: body) == ["Write the migration note"])
    }

    @Test("Action openers like \"need to\" count")
    func extractsActionOpeners() {
        let body = """
        Need to ask design about the empty state copy.
        Remember to renew the certificate.
        """

        #expect(extractor.extractTasks(from: body) == [
            "Need to ask design about the empty state copy",
            "Remember to renew the certificate"
        ])
    }

    // MARK: - Imperative detection

    @Test("An imperative sentence is a task", .enabled(if: LanguageAssets.areInstalled))
    func extractsImperatives() {
        #expect(extractor.extractTasks(from: "Ship the editor this week.") == ["Ship the editor this week"])
    }

    @Test("A descriptive sentence about the same action is not a task")
    func ignoresDescriptiveSentences() {
        #expect(extractor.extractTasks(from: "We agreed to ship the editor this week.").isEmpty)
    }

    @Test("Inflected verbs at the start don't count as imperatives")
    func ignoresInflectedOpeners() {
        // "Meeting" and "Shipped" are verb-ish but not base form, so not instructions.
        #expect(extractor.extractTasks(from: "Meeting ran long today.").isEmpty)
        #expect(extractor.extractTasks(from: "Shipped the editor yesterday.").isEmpty)
    }

    @Test("Questions are never tasks")
    func ignoresQuestions() {
        #expect(extractor.extractTasks(from: "Should we ship the editor this week?").isEmpty)
        #expect(extractor.extractTasks(from: "Ask design about the copy?").isEmpty)
    }

    @Test("A bare verb with no object is too thin to be a task")
    func ignoresSingleWordLines() {
        #expect(extractor.extractTasks(from: "Ship.").isEmpty)
    }

    // MARK: - Non-actionable text

    @Test("An ordinary paragraph yields nothing")
    func ignoresProse() {
        let body = """
        The team met to plan the release. Attendance was good. The coffee machine is \
        broken again, which nobody was happy about.
        """

        #expect(extractor.extractTasks(from: body).isEmpty)
    }

    @Test("Plain bullets still have to look actionable", .enabled(if: LanguageAssets.areInstalled))
    func plainBulletsNeedActionability() {
        let body = """
        - Attendance was good
        - Send the recap
        """

        #expect(extractor.extractTasks(from: body) == ["Send the recap"])
    }

    @Test("Blank text yields nothing")
    func ignoresBlankText() {
        #expect(extractor.extractTasks(from: "").isEmpty)
        #expect(extractor.extractTasks(from: "   \n\n ").isEmpty)
    }

    // MARK: - Cleanup

    @Test("Duplicates are collapsed, ignoring case")
    func dedupesTasks() {
        let body = """
        - [ ] Send the agenda
        TODO: send the agenda
        """

        #expect(extractor.extractTasks(from: body) == ["Send the agenda"])
    }

    @Test("Trailing punctuation is trimmed and the first letter capitalised")
    func normalisesText() {
        #expect(extractor.extractTasks(from: "- [ ] send the agenda.") == ["Send the agenda"])
    }

    // MARK: - Mixed input

    @Test("A realistic note yields only its action items, in order", .enabled(if: LanguageAssets.areInstalled))
    func extractsFromRealisticNote() {
        let body = """
        Sprint planning notes.

        We agreed to ship the editor this week.
        TODO: write the migration note for the schema change.
        - [ ] Ask design about the empty state copy
        - [x] Book the room
        The coffee machine is broken again.
        Update the changelog before the release.
        """

        #expect(extractor.extractTasks(from: body) == [
            "Write the migration note for the schema change",
            "Ask design about the empty state copy",
            "Update the changelog before the release"
        ])
    }
}
