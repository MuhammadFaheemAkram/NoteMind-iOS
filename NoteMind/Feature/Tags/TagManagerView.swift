//
//  TagManagerView.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import SwiftUI

/// Rename, recolour and delete tags. Reached from Settings.
struct TagManagerView: View {
    @State private var viewModel: TagManagerViewModel
    @State private var editing: Tag?
    @State private var pendingDeletion: TagUsage?

    init(viewModel: TagManagerViewModel) {
        _viewModel = State(wrappedValue: viewModel)
    }

    var body: some View {
        Group {
            if viewModel.isEmpty {
                EmptyStateView(
                    title: "No tags yet",
                    message: "Add a tag while writing a note and it'll show up here to rename, recolour or remove.",
                    systemImage: "tag"
                )
            } else {
                list
            }
        }
        .background(Theme.Palette.background)
        .navigationTitle("Tags")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { tag in
            TagEditorSheet(tag: tag) { name, colorHex in
                viewModel.rename(tag, to: name, colorHex: colorHex)
            }
        }
        .confirmationDialog(
            pendingDeletion.map { "Delete \"\($0.tag.name)\"?" } ?? "",
            isPresented: Binding(
                get: { pendingDeletion != nil },
                set: { if !$0 { pendingDeletion = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                if let pendingDeletion { viewModel.delete(pendingDeletion.tag) }
                pendingDeletion = nil
            }
            Button("Cancel", role: .cancel) { pendingDeletion = nil }
        } message: {
            Text("The tag is removed from \(pendingDeletion?.usageDescription.lowercased() ?? "its notes"). The notes themselves are kept.")
        }
        .alert(
            "Couldn't update the tag",
            isPresented: Binding(
                get: { viewModel.errorMessage != nil },
                set: { if !$0 { viewModel.dismissError() } }
            )
        ) {
            Button("OK", role: .cancel) { viewModel.dismissError() }
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
        .task { await viewModel.start() }
    }

    private var list: some View {
        List {
            ForEach(viewModel.tags) { usage in
                Button {
                    editing = usage.tag
                } label: {
                    HStack(spacing: Theme.Spacing.md) {
                        TagChip(name: usage.tag.name, colorHex: usage.tag.colorHex)
                        Spacer(minLength: Theme.Spacing.sm)
                        Text(usage.usageDescription)
                            .font(Theme.Typography.caption)
                            .foregroundStyle(Theme.Palette.secondaryText)
                        Image(systemName: "chevron.right")
                            .font(Theme.Typography.caption)
                            .foregroundStyle(Theme.Palette.secondaryText)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .swipeActions(edge: .trailing) {
                    Button(role: .destructive) {
                        pendingDeletion = usage
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .animation(Theme.Motion.standard, value: viewModel.tags)
    }
}

/// Rename and recolour one tag.
private struct TagEditorSheet: View {
    @Environment(\.dismiss) private var dismiss

    let tag: Tag
    let onSave: (_ name: String, _ colorHex: String) -> Void

    @State private var name: String
    @State private var colorHex: String

    init(tag: Tag, onSave: @escaping (_ name: String, _ colorHex: String) -> Void) {
        self.tag = tag
        self.onSave = onSave
        _name = State(initialValue: tag.name)
        _colorHex = State(initialValue: tag.colorHex)
    }

    private let columns = Array(repeating: GridItem(.flexible()), count: 4)

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("Tag name", text: $name)
                        .autocorrectionDisabled()
                }

                Section("Colour") {
                    LazyVGrid(columns: columns, spacing: Theme.Spacing.md) {
                        ForEach(Theme.Palette.tagSwatches, id: \.self) { swatch in
                            Button {
                                colorHex = swatch
                            } label: {
                                Circle()
                                    .fill(Color(hex: swatch))
                                    .frame(height: 34)
                                    .overlay(
                                        Circle()
                                            .strokeBorder(Theme.Palette.primaryText, lineWidth: colorHex == swatch ? 2 : 0)
                                    )
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Colour \(swatch)")
                            .accessibilityAddTraits(colorHex == swatch ? [.isButton, .isSelected] : .isButton)
                        }
                    }
                    .padding(.vertical, Theme.Spacing.xs)
                }

                Section("Preview") {
                    TagChip(name: name.isBlank ? tag.name : name, colorHex: colorHex)
                }
            }
            .navigationTitle("Edit Tag")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") {
                        onSave(name, colorHex)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(name.isBlank)
                }
            }
        }
        .presentationDetents([.medium])
    }
}

#Preview {
    let environment = AppEnvironment.preview()
    return NavigationStack {
        TagManagerView(viewModel: TagManagerViewModel(environment: environment))
    }
    .environment(environment)
}
