//
//  NoteEditorViewModel.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation

@MainActor
@Observable
final class NoteEditorViewModel {

    /// Composing a brand-new note versus editing an existing one. Keeping this as an
    /// enum rather than an optional id makes the two flows readable at every branch.
    enum Mode: Equatable {
        case new
        case existing(noteID: UUID)

        var noteID: UUID? {
            if case .existing(let id) = self { return id }
            return nil
        }
    }

    let mode: Mode

    var title: String = ""
    var body: String = ""
    var newTagName: String = ""

    private(set) var availableTags: [Tag] = []
    private(set) var selectedTagIDs: Set<UUID> = []
    private(set) var errorMessage: String?
    private(set) var didSave = false
    private(set) var isSaving = false

    /// Stays the same when saving fails, so that a second try makes no second note.
    private let newNoteID = UUID()

    /// Nothing to save until there is some text — an entirely blank note is noise.
    var canSave: Bool {
        !(title.isBlank && body.isBlank) && !isSaving
    }

    var navigationTitle: String {
        mode == .new ? "New Note" : "Edit Note"
    }

    private let getNote: GetNoteUseCase
    private let createNote: CreateNoteUseCase
    private let updateNote: UpdateNoteUseCase
    private let observeTags: ObserveTagsUseCase
    private let addTag: AddTagUseCase

    init(
        mode: Mode,
        getNote: GetNoteUseCase,
        createNote: CreateNoteUseCase,
        updateNote: UpdateNoteUseCase,
        observeTags: ObserveTagsUseCase,
        addTag: AddTagUseCase
    ) {
        self.mode = mode
        self.getNote = getNote
        self.createNote = createNote
        self.updateNote = updateNote
        self.observeTags = observeTags
        self.addTag = addTag
    }

    convenience init(environment: AppEnvironment, noteID: UUID?) {
        self.init(
            mode: noteID.map(Mode.existing) ?? .new,
            getNote: environment.getNote,
            createNote: environment.createNote,
            updateNote: environment.updateNote,
            observeTags: environment.observeTags,
            addTag: environment.addTag
        )
    }

    func start() async {
        loadExistingNote()
        for await tags in observeTags() {
            availableTags = tags
        }
    }

    func toggleTag(_ tagID: UUID) {
        if selectedTagIDs.contains(tagID) {
            selectedTagIDs.remove(tagID)
        } else {
            selectedTagIDs.insert(tagID)
        }
    }

    /// Creates the tag if it's new, reuses it if it already exists, and attaches it
    /// either way — so typing an existing name can't produce a duplicate.
    func addAndSelectTag() {
        let name = newTagName.trimmed
        guard !name.isEmpty else { return }
        do {
            let tag = try addTag(name: name, existingTagCount: availableTags.count)
            selectedTagIDs.insert(tag.id)
            newTagName = ""
        } catch {
            errorMessage = message(for: error)
        }
    }

    func save() async {
        guard canSave else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            let tagIDs = Array(selectedTagIDs)
            switch mode {
            case .new:
                try await createNote(id: newNoteID, title: title, body: body, tagIDs: tagIDs)
            case .existing(let noteID):
                try await updateNote(id: noteID, title: title, body: body, tagIDs: tagIDs)
            }
            didSave = true
        } catch {
            errorMessage = message(for: error)
        }
    }

    func dismissError() {
        errorMessage = nil
    }

    private func loadExistingNote() {
        guard let noteID = mode.noteID else { return }
        do {
            guard let note = try getNote(id: noteID) else {
                errorMessage = AppError.notFound.errorDescription
                return
            }
            title = note.title
            body = note.body
            selectedTagIDs = Set(note.tags.map(\.id))
        } catch {
            errorMessage = message(for: error)
        }
    }

    private func message(for error: Error) -> String {
        (error as? AppError)?.errorDescription ?? error.localizedDescription
    }
}
