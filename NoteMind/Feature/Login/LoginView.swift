//
//  LoginView.swift
//  NoteMind
//
//  Created by BitFuse on 29/12/2026.
//

import SwiftUI

/// Sign up and log in. A sign up also has the name, the invitation code and the note about
/// privacy.
struct LoginView: View {

    private enum Field: Hashable {
        case name, email, password, inviteCode
    }

    @State private var viewModel: LoginViewModel
    @FocusState private var focus: Field?

    init(viewModel: LoginViewModel) {
        _viewModel = State(wrappedValue: viewModel)
    }

    var body: some View {
        NavigationStack {
            Form {
                header
                fields
                if viewModel.isSignUp { privacy }
                actions
            }
            .scrollDismissesKeyboard(.interactively)
            .disabled(viewModel.isWorking)
            .navigationTitle(viewModel.isSignUp ? "Make an account" : "Log in to NoteMind")
            .alert(
                "Remove the notes of \(viewModel.ownerToRemove?.name ?? "")?",
                isPresented: Binding(
                    get: { viewModel.ownerToRemove != nil },
                    set: { if !$0 { viewModel.keepNotes() } }
                ),
                presenting: viewModel.ownerToRemove
            ) { _ in
                Button("Remove and go on", role: .destructive) {
                    Task { await viewModel.submit(mayRemoveNotes: true) }
                }
                Button("Keep them", role: .cancel) { viewModel.keepNotes() }
            } message: { owner in
                Text("The notes on this device belong to \(owner.email). What is saved in that account stays there. But tasks, tags, summaries and conversations are only here, and are removed for ever when you log in with another account.")
            }
        }
    }

    private var header: some View {
        Section {
            if let user = viewModel.endedUser {
                Text("Your login has ended. Log in again as \(user.email) to go on where you were.")
            } else if let owner = viewModel.owner {
                Text("The notes of \(owner.email) are still on this device.")
            } else if viewModel.bringsNotes {
                Text("The notes on this device go into your account.")
            } else {
                Text("Your notes, with an assistant.")
            }
        }
        .foregroundStyle(Theme.Palette.secondaryText)
        .listRowBackground(Color.clear)
    }

    private var fields: some View {
        Section {
            if viewModel.isSignUp {
                field(error: viewModel.nameError) {
                    TextField("Name", text: $viewModel.name)
                        .textContentType(.name)
                        .focused($focus, equals: .name)
                        .submitLabel(.next)
                        .onSubmit { focus = .email }
                }
            }
            field(error: viewModel.emailError) {
                TextField("Email", text: $viewModel.email)
                    // `username` is what makes iOS offer the saved password for it.
                    .textContentType(.username)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($focus, equals: .email)
                    .submitLabel(.next)
                    .onSubmit { focus = .password }
            }
            field(
                error: viewModel.passwordError,
                help: viewModel.isSignUp ? "At least \(AccountValidator.minPasswordLength) characters" : nil
            ) {
                SecureField("Password", text: $viewModel.password)
                    .textContentType(viewModel.isSignUp ? .newPassword : .password)
                    .focused($focus, equals: .password)
                    .submitLabel(viewModel.isSignUp ? .next : .go)
                    .onSubmit {
                        if viewModel.isSignUp { focus = .inviteCode } else { submit() }
                    }
            }
            if viewModel.isSignUp {
                field(error: nil, help: "From the person who invited you") {
                    TextField("Invitation code", text: $viewModel.inviteCode)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($focus, equals: .inviteCode)
                        .submitLabel(.go)
                        .onSubmit { submit() }
                }
            }
        }
    }

    private var privacy: some View {
        Section {
            Text("Your notes are saved on the NoteMind server. For now, please write only made-up notes. The real AI runs on the free plan of Google Gemini, and Google may use what is sent to improve its products.")
                .font(Theme.Typography.snippet)
        }
    }

    private var actions: some View {
        Section {
            if let message = viewModel.errorMessage {
                Label(message, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(Theme.Palette.destructive)
            }
            NMButton(
                title: viewModel.isSignUp ? "Sign up" : "Log in",
                isLoading: viewModel.isWorking,
                fillsWidth: true
            ) {
                submit()
            }
            Button(viewModel.isSignUp ? "I have an account. Log in" : "New here? Sign up") {
                viewModel.isSignUp.toggle()
            }
            .frame(maxWidth: .infinity)
        }
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    private func field(
        error: String?,
        help: String? = nil,
        @ViewBuilder content: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            content()
            if let text = error ?? help {
                Text(text)
                    .font(Theme.Typography.caption)
                    .foregroundStyle(error == nil ? Theme.Palette.secondaryText : Theme.Palette.destructive)
            }
        }
    }

    private func submit() {
        focus = nil
        Task { await viewModel.submit() }
    }
}

#Preview {
    LoginView(viewModel: LoginViewModel(environment: .preview(seeded: false)))
}
