//
//  AccountNotesTests.swift
//  NoteMindTests
//
//  Created by BitFuse on 29/12/2026.
//

import Foundation
import Testing

@testable import NoteMind

/// The notes of an account on this device: what a change does, and what a login does.
@MainActor
@Suite(.serialized)
struct AccountNotesTests {

    @MainActor
    private struct Phone {
        let server: AccountServer
        let device: SwiftDataNoteRepository
        let ai: SwiftDataAIRepository
        let logins: LoginStore
        let settings: SettingsStore
        let accounts: ServerAccountRepository
        let notes: ServerFirstNoteRepository

        var titles: Set<String> { get throws { Set(try device.accountNotes(onlyUnsaved: false).map(\.title)) } }
    }

    private static let ali = User(id: "a11", name: "Ali", email: "ali@example.com")

    private func phone(_ server: AccountServer, isLoggedIn: Bool = true, as user: User? = nil) throws -> Phone {
        let (device, ai) = try TestFactory.makeAIStack()
        let logins = try TestFactory.makeLoginStore(server.stub, isLoggedIn: isLoggedIn)
        if let user { try logins.save(Login(user: user, tokens: Tokens(access: "x", refresh: "y"))) }
        let settings = SettingsStore(defaults: TestFactory.defaults())
        return Phone(
            server: server,
            device: device,
            ai: ai,
            logins: logins,
            settings: settings,
            accounts: try TestFactory.makeAccounts(server.stub, logins: logins, device: device, settings: settings),
            notes: ServerFirstNoteRepository(
                device: device,
                account: AccountNotes(api: try TestFactory.makeAPI(server.stub, logins: logins)),
                logins: logins,
                clock: FixedClock()
            )
        )
    }

    private func logIn(_ phone: Phone) async throws {
        try await phone.accounts.logIn(email: phone.server.user.email, password: "kitabein")
    }

    // MARK: - Changes

    @Test("New, edit and delete reach the server and the device")
    func changes() async throws {
        let phone = try phone(AccountServer())
        let id = UUID()
        let serverID = id.uuidString.lowercased()

        try await phone.notes.createNote(id: id, title: " Call ", body: "One", tagIDs: [])
        #expect(try phone.server.note(serverID)?["title"] as? String == "Call")
        #expect(try phone.device.note(id: id)?.title == "Call")
        #expect(try phone.device.accountNotes(onlyUnsaved: true).isEmpty)

        try await phone.notes.updateNote(id: id, title: "Call", body: "Two", tagIDs: [])
        #expect(phone.server.ids == [serverID])
        #expect(try phone.server.note(serverID)?["content"] as? String == "Two")
        #expect(try phone.device.note(id: id)?.body == "Two")

        try await phone.notes.deleteNote(id: id)
        #expect(phone.server.ids.isEmpty)
        #expect(try phone.device.note(id: id) == nil)
    }

    @Test("The original words of a spoken note survive an edit and a new phone")
    func transcript() async throws {
        let server = AccountServer()
        let first = try phone(server)
        let id = UUID()
        let serverID = id.uuidString.lowercased()
        try await first.notes.createNote(
            id: id, title: "Meeting", body: "With Nadia.", tagIDs: [], transcript: "نادیہ کے ساتھ meeting"
        )
        try await first.notes.updateNote(id: id, title: "Meeting", body: "With Hina.", tagIDs: [])
        #expect(try first.device.note(id: id)?.transcript == "نادیہ کے ساتھ meeting")
        #expect(try server.note(serverID)?["transcript"] as? String == "نادیہ کے ساتھ meeting")

        let second = try phone(server, isLoggedIn: false)
        try await logIn(second)
        #expect(try second.device.note(id: id)?.transcript == "نادیہ کے ساتھ meeting")
        #expect(try second.device.note(id: id)?.body == "With Hina.")
    }

    @Test("Without a connection a change is refused, and the device stays as it was")
    func offline() async throws {
        let phone = try phone(AccountServer())
        let id = UUID()
        try await phone.notes.createNote(id: id, title: "Call", body: "One", tagIDs: [])
        phone.server.fail { _ in .noConnection }

        let edit = await #expect(throws: ServerError.self) {
            try await phone.notes.updateNote(id: id, title: "Call", body: "Two", tagIDs: [])
        }
        #expect(edit?.message.hasPrefix("Not saved. The server can't be reached") == true)
        let delete = await #expect(throws: ServerError.self) { try await phone.notes.deleteNote(id: id) }
        #expect(delete?.message.hasPrefix("Not deleted.") == true)
        await #expect(throws: ServerError.self) {
            try await phone.notes.createNote(id: UUID(), title: "New", body: "", tagIDs: [])
        }

        #expect(try phone.titles == ["Call"])
        #expect(try phone.device.note(id: id)?.body == "One")
    }

    @Test("A note from Android keeps its id, in the letters that Android wrote")
    func sameID() async throws {
        let lower = UUID().uuidString.lowercased()
        let phone = try phone(AccountServer(notes: [lower: AccountServer.note("Android"), "7f3a": AccountServer.note("Odd")]))
        try await logIn(phone)

        for id in [lower, "7f3a"] {
            let noteID = try #require(try phone.device.noteID(ofServerID: id))
            try await phone.notes.updateNote(id: noteID, title: "Edited here", body: "", tagIDs: [])
        }

        #expect(phone.server.ids == [lower, "7f3a"])
        #expect(try phone.server.note(lower)?["title"] as? String == "Edited here")
        #expect(try phone.server.note("7f3a")?["created_at"] as? String == "2027-03-03T10:00:00.000Z")
    }

    @Test("A note that is too long is not sent")
    func tooLong() async throws {
        let phone = try phone(AccountServer())
        await #expect(throws: ServerError.self) {
            try await phone.notes.createNote(
                id: UUID(), title: "", body: String(repeating: "a", count: 100_001), tagIDs: []
            )
        }
        #expect(phone.server.stub.requests.isEmpty)
    }

    @Test("Leaving the screen can't stop a save between the server and the device")
    func leaving() async throws {
        let phone = try phone(AccountServer())
        let id = UUID()
        let task = Task { try await phone.notes.createNote(id: id, title: "Call", body: "", tagIDs: []) }
        task.cancel()
        _ = try await task.value
        #expect(phone.server.ids.count == 1)
        #expect(try phone.device.note(id: id) != nil)
    }

    @Test("Saving fails in the editor: the text stays, and the next try makes no second note")
    func editor() async throws {
        let phone = try phone(AccountServer())
        let viewModel = NoteEditorViewModel(
            mode: .new,
            getNote: GetNoteUseCase(repository: phone.notes),
            createNote: CreateNoteUseCase(repository: phone.notes),
            updateNote: UpdateNoteUseCase(repository: phone.notes),
            observeTags: ObserveTagsUseCase(repository: phone.notes),
            addTag: AddTagUseCase(repository: phone.notes)
        )
        viewModel.title = "Call"
        phone.server.fail { _ in .noConnection }
        await viewModel.save()
        #expect(viewModel.errorMessage?.hasPrefix("Not saved.") == true)
        #expect(viewModel.title == "Call")
        #expect(!viewModel.didSave && !viewModel.isSaving)

        phone.server.fail(nil)
        await viewModel.save()
        #expect(viewModel.didSave)
        let paths = Set(phone.server.stub.requests.map(\.path))
        #expect(paths.count == 1)
    }

    // MARK: - Login

    @Test("A login fetches the notes, and brings the old ones along")
    func firstLogin() async throws {
        let phone = try phone(AccountServer(notes: ["7f3a": AccountServer.note("Android")]), isLoggedIn: false)
        let work = try phone.device.addTag(name: "Work", colorHex: "#5B6CF0")
        let old = try phone.device.createNote(title: "From before", body: "TODO: call Ali", tagIDs: [work.id])
        try await phone.ai.extractTasks(from: old)

        try await logIn(phone)

        #expect(phone.server.ids == ["7f3a", old.id.uuidString.lowercased()])
        #expect(try phone.titles == ["Android", "From before"])
        #expect(try phone.device.note(id: old.id)?.tags.map(\.name) == ["Work"])
        #expect(phone.logins.state == .loggedIn(TestFactory.sara))
        let tasks = StreamProbe(phone.ai.observeTasks(noteID: old.id))
        defer { tasks.stop() }
        #expect(await tasks.waitFor(count: 1)?.count == 1)
    }

    @Test("The next login sees what changed on another phone")
    func nextLogin() async throws {
        let phone = try phone(AccountServer(notes: ["a": AccountServer.note("A"), "b": AccountServer.note("B")]))
        try await logIn(phone)
        phone.logins.logOut()
        let puts = phone.server.stub.requests.filter { $0.method == "PUT" }.count
        phone.server.fail { request in
            request.method == "GET"
                ? .json(Data("{\"notes\": [{\"local_id\": \"b\", \"title\": \"B2\", \"content\": \"\", \"created_at\": \"2027-03-03T10:00:00Z\", \"updated_at\": \"2027-03-04T10:00:00Z\"}]}".utf8))
                : nil
        }
        try await logIn(phone)

        #expect(try phone.titles == ["B2"])
        // A note that was deleted elsewhere must not come back from here.
        #expect(phone.server.stub.requests.filter { $0.method == "PUT" }.count == puts)
    }

    @Test("Without the notes there is no login", arguments: ["GET", "PUT"])
    func notesFail(method: String) async throws {
        let phone = try phone(AccountServer(), isLoggedIn: false)
        try phone.device.createNote(title: "From before", body: "", tagIDs: [])
        phone.server.fail { $0.method == method ? .noConnection : nil }

        let error = await #expect(throws: ServerError.self) { try await logIn(phone) }

        #expect(error?.message.contains("not logged in yet") == true)
        #expect(phone.logins.state == .loggedOut(lastUser: nil, hasEnded: false))
        #expect(try phone.titles == ["From before"])

        phone.server.fail(nil)
        try await logIn(phone)
        #expect(phone.server.ids.count == 1)
    }

    @Test("A note that is too long for the account stays here, and doesn't block the login")
    func tooLongAtLogin() async throws {
        let phone = try phone(AccountServer(), isLoggedIn: false)
        try phone.device.createNote(title: "Long", body: String(repeating: "a", count: 100_001), tagIDs: [])
        try await logIn(phone)
        #expect(phone.server.ids.isEmpty)
        #expect(try phone.titles == ["Long"])
    }

    @Test("The server lost the account: the same person brings all notes again")
    func lostAccount() async throws {
        let old = User(id: "old", name: "Sara", email: TestFactory.sara.email)
        let phone = try phone(AccountServer(), as: old)
        try phone.device.replaceNotes(with: [
            AccountNote(id: "7f3a", title: "Kept", body: "", createdAt: .now, updatedAt: .now)
        ])
        try await logIn(phone)
        #expect(phone.server.ids == ["7f3a"])
        #expect(try phone.titles == ["Kept"])
    }

    @Test("Somebody else is asked first, and then finds nothing of the old user")
    func somebodyElse() async throws {
        let phone = try phone(AccountServer(user: Self.ali, notes: ["7f3a": AccountServer.note("Ali's")]))
        try phone.device.createNote(title: "Sara's", body: "", tagIDs: [])
        try phone.device.addTag(name: "Private", colorHex: "#5B6CF0")
        phone.settings.aiEngine = .server
        phone.settings.askMyNotes = true
        phone.logins.logOut()
        let viewModel = LoginViewModel(
            signUp: SignUpUseCase(repository: phone.accounts),
            logIn: LogInUseCase(repository: phone.accounts),
            account: phone.logins.state
        )
        viewModel.email = "Ali@Example.com"
        viewModel.password = "kitabein"

        await viewModel.submit()
        #expect(viewModel.ownerToRemove == TestFactory.sara)
        #expect(phone.server.stub.requests.isEmpty)

        viewModel.keepNotes()
        #expect(try phone.titles == ["Sara's"])

        await viewModel.submit(mayRemoveNotes: true)
        #expect(phone.logins.state == .loggedIn(Self.ali))
        #expect(try phone.titles == ["Ali's"])
        // Nothing of Sara went into the account of Ali.
        #expect(phone.server.ids == ["7f3a"])
        let tags = StreamProbe(phone.device.observeTags())
        defer { tags.stop() }
        #expect(await tags.waitFor(count: 1)?.isEmpty == true)
        #expect(phone.settings.aiEngine == .onDevice)
        #expect(!phone.settings.askMyNotes)
    }

    @Test("Somebody else with a wrong password removes nothing")
    func wrongPassword() async throws {
        let phone = try phone(AccountServer(user: Self.ali))
        try phone.device.createNote(title: "Sara's", body: "", tagIDs: [])
        phone.logins.logOut()
        phone.server.fail { _ in .json(Data("{\"code\": \"UNAUTHORIZED\"}".utf8), status: 401) }

        await #expect(throws: ServerError.self) { try await logIn(phone) }
        #expect(try phone.titles == ["Sara's"])
        #expect(phone.logins.state.user == TestFactory.sara)
    }

    // MARK: - Delete the account

    @Test("Deleting the account needs the right password, and then leaves nothing")
    func deleteAccount() async throws {
        let phone = try phone(AccountServer())
        try await phone.notes.createNote(id: UUID(), title: "Call", body: "", tagIDs: [])
        phone.settings.askMyNotes = true
        let viewModel = DeleteAccountViewModel(deleteAccount: DeleteAccountUseCase(repository: phone.accounts))
        viewModel.password = "wrong"
        phone.server.fail { _ in .json(Data("{\"code\": \"WRONG_PASSWORD\"}".utf8), status: 422) }
        await viewModel.delete()
        #expect(viewModel.errorMessage == "The password is wrong.")
        #expect(phone.logins.state == .loggedIn(TestFactory.sara))
        #expect(try phone.titles == ["Call"])

        phone.server.fail(nil)
        viewModel.password = "kitabein"
        await viewModel.delete()
        #expect(phone.logins.state == .loggedOut(lastUser: nil, hasEnded: false))
        #expect(try phone.device.isEmpty())
        #expect(!phone.settings.askMyNotes)
    }

    // MARK: - Ask my notes in Settings

    @Test("The server hears first who may read the notes, and without it nothing changes")
    func askSetting() async throws {
        let phone = try phone(AccountServer())
        let api = try TestFactory.makeAPI(phone.server.stub, logins: phone.logins)
        let allow = AllowAskMyNotesUseCase(
            repository: ServerAskRepository(api: api, device: phone.device), settings: phone.settings
        )
        let choose = ChooseEngineUseCase(allowAskMyNotes: allow, settings: phone.settings)
        try await choose(.server)
        #expect(phone.server.stub.requests.isEmpty)
        try await allow(true)
        #expect(phone.settings.askMyNotes)

        phone.server.fail { _ in .noConnection }
        let error = await #expect(throws: ServerError.self) { try await choose(.onDevice) }
        #expect(error?.message.hasPrefix("Nothing has changed.") == true)
        #expect(phone.settings.aiEngine == .server)
        #expect(phone.settings.askMyNotes)

        phone.server.fail(nil)
        try await choose(.onDevice)
        #expect(phone.settings.aiEngine == .onDevice)
        #expect(!phone.settings.askMyNotes)
        let last = try #require(phone.server.stub.requests(to: "me/ask-my-notes").last)
        #expect(try Contract.object(last.body) == ["on": false])
    }
}
