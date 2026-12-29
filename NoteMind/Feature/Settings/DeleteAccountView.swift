//
//  DeleteAccountView.swift
//  NoteMind
//
//  Created by BitFuse on 29/12/2026.
//

import SwiftUI

/// Asks for the password again, so that nobody can do this who only finds the phone unlocked.
struct DeleteAccountView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: DeleteAccountViewModel

    init(viewModel: DeleteAccountViewModel) {
        _viewModel = State(wrappedValue: viewModel)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("Your account is deleted, with everything in it on the server, and all notes, tasks and conversations on this device. Nobody can bring them back.")
                }
                Section {
                    SecureField("Your password", text: $viewModel.password)
                        .textContentType(.password)
                    if let message = viewModel.errorMessage {
                        Label(message, systemImage: "exclamationmark.triangle")
                            .font(Theme.Typography.snippet)
                            .foregroundStyle(Theme.Palette.destructive)
                    }
                }
                Section {
                    NMButton(
                        title: "Delete for ever",
                        style: .destructive,
                        isLoading: viewModel.isWorking,
                        fillsWidth: true
                    ) {
                        Task { await viewModel.delete() }
                    }
                    .disabled(!viewModel.canDelete)
                }
                .listRowBackground(Color.clear)
            }
            .disabled(viewModel.isWorking)
            .navigationTitle("Delete your account?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .disabled(viewModel.isWorking)
                }
            }
        }
        .interactiveDismissDisabled(viewModel.isWorking)
    }
}

#Preview {
    DeleteAccountView(viewModel: DeleteAccountViewModel(deleteAccount: AppEnvironment.preview().deleteAccount))
}
