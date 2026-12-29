//
//  NoteEditorView.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import SwiftUI

/// Title, body and tags. Saving is explicit rather than autosaved so the Save button
/// can also be the thing that pops the screen — and so the flow is testable as one
/// discrete action.
struct NoteEditorView: View {
    @Environment(Router.self) private var router
    @State private var viewModel: NoteEditorViewModel
    @FocusState private var focus: Field?

    private enum Field: Hashable {
        case title, body, newTag
    }

    init(viewModel: NoteEditorViewModel) {
        _viewModel = State(wrappedValue: viewModel)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
                titleField
                tagSection
                bodyEditor
            }
            .padding(Theme.Spacing.lg)
        }
        .background(Theme.Palette.background)
        .navigationTitle(viewModel.navigationTitle)
        .navigationBarTitleDisplayMode(.inline)
        // What is typed now would not be saved, and leaving now would hide that saving failed.
        .disabled(viewModel.isSaving)
        .navigationBarBackButtonHidden(viewModel.isSaving)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if viewModel.isSaving {
                    ProgressView()
                        .accessibilityLabel("Saving")
                } else {
                    Button("Save") { Task { await viewModel.save() } }
                        .fontWeight(.semibold)
                        .disabled(!viewModel.canSave)
                }
            }
            ToolbarItem(placement: .keyboard) {
                HStack {
                    Spacer()
                    Button("Done") { focus = nil }
                }
            }
        }
        .alert(
            "Couldn't save",
            isPresented: Binding(
                get: { viewModel.errorMessage != nil },
                set: { if !$0 { viewModel.dismissError() } }
            )
        ) {
            Button("OK", role: .cancel) { viewModel.dismissError() }
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
        .onChange(of: viewModel.didSave) { _, didSave in
            // The view owns navigation; the view model only reports that it finished.
            if didSave { router.pop() }
        }
        .task { await viewModel.start() }
    }

    // MARK: - Sections

    private var titleField: some View {
        TextField("Title", text: $viewModel.title)
            .font(Theme.Typography.screenTitle)
            .textInputAutocapitalization(.sentences)
            .focused($focus, equals: .title)
            .submitLabel(.next)
            .onSubmit { focus = .body }
    }

    private var tagSection: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Text("Tags")
                .font(Theme.Typography.sectionTitle)
                .foregroundStyle(Theme.Palette.secondaryText)

            if !viewModel.availableTags.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: Theme.Spacing.sm) {
                        ForEach(viewModel.availableTags) { tag in
                            Button {
                                viewModel.toggleTag(tag.id)
                            } label: {
                                TagChip(
                                    name: tag.name,
                                    colorHex: tag.colorHex,
                                    isSelected: viewModel.selectedTagIDs.contains(tag.id)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, Theme.Spacing.xxs)
                }
                .scrollIndicators(.hidden)
            }

            HStack(spacing: Theme.Spacing.sm) {
                TextField("Add a tag", text: $viewModel.newTagName)
                    .textFieldStyle(.plain)
                    .autocorrectionDisabled()
                    .focused($focus, equals: .newTag)
                    .submitLabel(.done)
                    .onSubmit { viewModel.addAndSelectTag() }
                Button {
                    viewModel.addAndSelectTag()
                } label: {
                    Image(systemName: "plus.circle.fill")
                }
                .buttonStyle(.plain)
                .disabled(viewModel.newTagName.isBlank)
                .accessibilityLabel("Add tag")
            }
            .padding(.vertical, Theme.Spacing.sm)
            .padding(.horizontal, Theme.Spacing.md)
            .background(Theme.Palette.surface, in: Capsule())
        }
    }

    private var bodyEditor: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Text("Note")
                .font(Theme.Typography.sectionTitle)
                .foregroundStyle(Theme.Palette.secondaryText)

            ZStack(alignment: .topLeading) {
                // TextEditor has no placeholder of its own.
                if viewModel.body.isEmpty {
                    Text("Write anything. NoteMind can summarize it and pull out the action items later.")
                        .font(Theme.Typography.body)
                        .foregroundStyle(Theme.Palette.secondaryText)
                        .padding(.top, Theme.Spacing.sm)
                        .padding(.leading, Theme.Spacing.xs + 1)
                        .allowsHitTesting(false)
                }
                TextEditor(text: $viewModel.body)
                    .font(Theme.Typography.body)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 260)
                    .focused($focus, equals: .body)
            }
            .padding(Theme.Spacing.sm)
            .background(Theme.Palette.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous))
        }
    }
}

#Preview("New note") {
    let environment = AppEnvironment.preview()
    return NavigationStack {
        NoteEditorView(viewModel: NoteEditorViewModel(environment: environment, noteID: nil))
    }
    .environment(environment)
    .environment(Router())
}
