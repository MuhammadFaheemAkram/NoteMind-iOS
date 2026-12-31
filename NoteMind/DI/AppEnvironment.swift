//
//  AppEnvironment.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation
import SwiftData

/// The composition root. Everything the app depends on is built here once and
/// handed down through SwiftUI's environment — there is no service locator and no
/// third-party DI container (conventions §1).
@MainActor
@Observable
final class AppEnvironment {

    let settingsStore: SettingsStore
    let clock: any AppClock
    let modelContainer: ModelContainer
    let noteRepository: any NoteRepository
    /// The notes on this device, without the account. Screens change notes with the use cases;
    /// previews and the demo library write here.
    let deviceNotes: SwiftDataNoteRepository
    let aiRepository: any AIRepository

    /// The engine on the device and the real AI, behind one protocol. See `docs/AI_ENGINE.md`.
    let aiService: any AIService

    /// Who is logged in. `RootView` shows the login screen from its `state`.
    let loginStore: LoginStore

    /// `true` when the on-disk store could not be opened and the app fell back to a
    /// throwaway in-memory one. Surfaced in Settings so the user is told their notes
    /// are not being saved, rather than discovering it after a relaunch.
    let isUsingEphemeralStore: Bool

    // MARK: Note use cases

    let observeNotes: ObserveNotesUseCase
    let getNote: GetNoteUseCase
    let createNote: CreateNoteUseCase
    let updateNote: UpdateNoteUseCase
    let deleteNote: DeleteNoteUseCase
    let searchNotes: SearchNotesUseCase
    let observeTags: ObserveTagsUseCase
    let addTag: AddTagUseCase
    let updateTag: UpdateTagUseCase
    let deleteTag: DeleteTagUseCase

    // MARK: Account use cases

    let signUp: SignUpUseCase
    let logIn: LogInUseCase
    let logOut: LogOutUseCase
    let deleteAccount: DeleteAccountUseCase

    // MARK: AI use cases

    let summarizeNote: SummarizeNoteUseCase
    let extractTasks: ExtractTasksUseCase
    let observeSummary: ObserveSummaryUseCase
    let observeTasks: ObserveTasksUseCase
    let toggleTask: ToggleTaskUseCase
    let deleteTask: DeleteTaskUseCase
    let clearAIHistory: ClearAIHistoryUseCase
    let askNote: AskNoteUseCase
    let loadChatHistory: LoadChatHistoryUseCase
    let clearChat: ClearChatUseCase
    let askMyNotes: AskMyNotesUseCase
    let rateAnswer: RateAnswerUseCase
    let allowAskMyNotes: AllowAskMyNotesUseCase
    let chooseEngine: ChooseEngineUseCase
    let writeVoiceNote: WriteVoiceNoteUseCase

    init(
        settingsStore: SettingsStore,
        modelContainer: ModelContainer,
        server: ServerConfig = .none,
        clock: any AppClock = SystemClock(),
        isUsingEphemeralStore: Bool = false
    ) {
        self.settingsStore = settingsStore
        self.modelContainer = modelContainer

        let loginStore = LoginStore(server: server)
        let api = NoteMindAPI(server: server, logins: loginStore)
        let aiService = SwitchingAIService(onDevice: FakeAIService(), server: RemoteAIService(api: api))
        self.loginStore = loginStore
        self.aiService = aiService

        self.clock = clock
        self.isUsingEphemeralStore = isUsingEphemeralStore

        // One broadcaster shared by both repositories: notes and AI output are linked by
        // cascade delete, so a write in one has to republish the other.
        let broadcaster = StoreChangeBroadcaster()

        let deviceNotes = SwiftDataNoteRepository(
            container: modelContainer,
            broadcaster: broadcaster,
            clock: clock
        )
        self.deviceNotes = deviceNotes
        // A build without a server has no account, so there the device is all there is.
        let noteRepository: any NoteRepository = server.isConfigured
            ? ServerFirstNoteRepository(
                device: deviceNotes, account: AccountNotes(api: api), logins: loginStore, clock: clock
            )
            : deviceNotes

        let accountRepository = ServerAccountRepository(
            api: api, logins: loginStore, device: deviceNotes, settings: settingsStore
        )
        self.signUp = SignUpUseCase(repository: accountRepository)
        self.logIn = LogInUseCase(repository: accountRepository)
        self.logOut = LogOutUseCase(repository: accountRepository)
        self.deleteAccount = DeleteAccountUseCase(repository: accountRepository)

        self.writeVoiceNote = WriteVoiceNoteUseCase(repository: ServerVoiceRepository(api: api))

        let askRepository = ServerAskRepository(api: api, device: deviceNotes)
        let allowAskMyNotes = AllowAskMyNotesUseCase(repository: askRepository, settings: settingsStore)
        self.askMyNotes = AskMyNotesUseCase(repository: askRepository)
        self.rateAnswer = RateAnswerUseCase(repository: askRepository)
        self.allowAskMyNotes = allowAskMyNotes
        self.chooseEngine = ChooseEngineUseCase(allowAskMyNotes: allowAskMyNotes, settings: settingsStore)

        let aiRepository = SwiftDataAIRepository(
            container: modelContainer,
            service: aiService,
            broadcaster: broadcaster,
            clock: clock
        )
        self.noteRepository = noteRepository
        self.aiRepository = aiRepository

        self.observeNotes = ObserveNotesUseCase(repository: noteRepository)
        self.getNote = GetNoteUseCase(repository: noteRepository)
        self.createNote = CreateNoteUseCase(repository: noteRepository)
        self.updateNote = UpdateNoteUseCase(repository: noteRepository)
        self.deleteNote = DeleteNoteUseCase(repository: noteRepository)
        self.searchNotes = SearchNotesUseCase()
        self.observeTags = ObserveTagsUseCase(repository: noteRepository)
        self.addTag = AddTagUseCase(repository: noteRepository)
        self.updateTag = UpdateTagUseCase(repository: noteRepository)
        self.deleteTag = DeleteTagUseCase(repository: noteRepository)

        self.summarizeNote = SummarizeNoteUseCase(repository: aiRepository, settings: settingsStore)
        self.extractTasks = ExtractTasksUseCase(repository: aiRepository, settings: settingsStore)
        self.observeSummary = ObserveSummaryUseCase(repository: aiRepository)
        self.observeTasks = ObserveTasksUseCase(repository: aiRepository)
        self.toggleTask = ToggleTaskUseCase(repository: aiRepository)
        self.deleteTask = DeleteTaskUseCase(repository: aiRepository)
        self.clearAIHistory = ClearAIHistoryUseCase(repository: aiRepository)
        self.askNote = AskNoteUseCase(repository: aiRepository, settings: settingsStore)
        self.loadChatHistory = LoadChatHistoryUseCase(repository: aiRepository)
        self.clearChat = ClearChatUseCase(repository: aiRepository)
    }

    /// Wiring used by the running app.
    static func live() -> AppEnvironment {
        MicrophoneRecorder.removeLeftover()
        do {
            return AppEnvironment(
                settingsStore: SettingsStore(),
                modelContainer: try PersistenceController.makeContainer(),
                server: .fromBundle()
            )
        } catch {
            // A corrupt or unreadable store shouldn't be a launch crash. Run on an
            // in-memory container and tell the user in Settings.
            return AppEnvironment(
                settingsStore: SettingsStore(),
                modelContainer: try! PersistenceController.makeContainer(inMemory: true),
                server: .fromBundle(),
                isUsingEphemeralStore: true
            )
        }
    }

    /// Wiring used by SwiftUI previews — an in-memory store and an isolated defaults
    /// suite, so previews never touch the real user's notes or settings.
    static func preview(seeded: Bool = true) -> AppEnvironment {
        let defaults = UserDefaults(suiteName: "com.bitfuse.notemind.previews") ?? .standard
        let container = try! PersistenceController.makeContainer(inMemory: true)
        let environment = AppEnvironment(
            settingsStore: SettingsStore(defaults: defaults),
            modelContainer: container,
            isUsingEphemeralStore: true
        )
        if seeded {
            _ = try? environment.seedPreviewContent()
        }
        return environment
    }

    @discardableResult
    private func seedPreviewContent() throws -> Note {
        let work = try addTag(name: "Work", existingTagCount: 0)
        let ideas = try addTag(name: "Ideas", existingTagCount: 1)

        let planning = try deviceNotes.createNote(
            title: "Sprint planning",
            body: """
            We agreed to ship the editor this week.
            TODO: write the migration note for the schema change.
            Need to ask design about the empty state copy.
            The team wants the summarizer to run entirely on device.
            """,
            tagIDs: [work.id]
        )
        try deviceNotes.createNote(
            title: "Reading list",
            body: "Structured concurrency talk from WWDC. The SwiftData deep dive. Notes on extractive summarization.",
            tagIDs: [ideas.id]
        )
        return planning
    }
}
