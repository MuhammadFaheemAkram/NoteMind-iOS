# Architecture

NoteMind is a layered SwiftUI app with one hard rule: **dependencies point inward.** The
domain layer knows nothing about SwiftUI, SwiftData, or the AI engine. Everything else
depends on it.

```
┌─────────────────────────────────────────────────────────────────────┐
│ Feature                                                             │
│   SwiftUI views  ──intents──▶  @Observable view models (@MainActor) │
│                  ◀──read-only state──                               │
└─────────────────────────────────────────────────────────────────────┘
                    │ calls                    ▲ domain values
                    ▼                          │
┌─────────────────────────────────────────────────────────────────────┐
│ Domain          UseCases · Repository protocols · Models            │
│                 (no imports beyond Foundation)                      │
└─────────────────────────────────────────────────────────────────────┘
                    ▲ implemented by
                    │
┌─────────────────────────────────────────────────────────────────────┐
│ Data            SwiftDataNoteRepository · SwiftDataAIRepository     │
│                 ServerFirstNoteRepository · ServerAskRepository     │
│                 ServerAccountRepository · NoteMindAPI · LoginStore  │
│                 Mappers: @Model ──▶ domain struct                   │
└─────────────────────────────────────────────────────────────────────┘
                    │ uses
                    ▼
┌─────────────────────────────────────────────────────────────────────┐
│ Core            Persistence (SwiftData) · AI engines · Settings     │
│                 Design system · Navigation · Common                 │
└─────────────────────────────────────────────────────────────────────┘
                    ▲ all wired together once by
┌─────────────────────────────────────────────────────────────────────┐
│ DI              AppEnvironment — the composition root               │
└─────────────────────────────────────────────────────────────────────┘
```

## The layers

### Domain

Plain Swift. `Note`, `Tag`, `NoteSummary`, `GeneratedTask`, `ChatMessage` are `Sendable`
structs; `NoteRepository` and `AIRepository` are protocols describing what the app needs
from storage; use cases are small types naming one intent each.

Nothing here imports SwiftUI or SwiftData. That is what makes the domain testable without a
store and portable to a widget or a watch target.

**Why use cases at all**, when most are one line? Because a view model's dependency list
then reads as a list of things it can *do* (`summarizeNote`, `deleteTask`) rather than as a
storage API, and because they are the seam where cross-cutting behaviour goes.
`SummarizeNoteUseCase` reads the user's length preference so neither the view model nor the
engine has to know the setting exists.

### Data

The only code that touches `ModelContext`. Two repositories, both `@MainActor`, both
mapping `@Model` classes to domain structs at the boundary.

**Why `@MainActor`?** `ModelContext` is not `Sendable` and belongs to the actor that created
it. Both repositories drive `container.mainContext`, so pinning them to the main actor is
what makes the whole thing provably safe under Swift 6 instead of requiring
`nonisolated(unsafe)` escape hatches. For a local note library the reads are microseconds.
If something genuinely expensive appeared — bulk import, full-text indexing — the answer is a
`@ModelActor` background actor behind the same protocol, and nothing above the protocol
changes.

**Why separate `@Model` from the domain struct?** Three reasons: `@Model` classes aren't
`Sendable`, so they can't cross to the background actor the AI engine runs on; they're bound
to a context, so passing one around risks faults after that context goes away; and they
couple the domain to the schema, so a column rename would ripple into every view model.

### Core

Infrastructure. SwiftData entities and the container factory, the AI engine, the settings
store, the design system, navigation types, shared utilities.

### Feature

One folder per screen: a `@MainActor @Observable` view model and a near-stateless view. View
models expose read-only state and take intents as methods. Views own navigation — a view
model reports that it finished, it does not pop a screen.

### DI

`AppEnvironment` builds everything once. Constructor injection, protocol dependencies, no
singletons, no service locator, no third-party container. It reaches views through
Observation-based environment injection (`.environment(environment)` /
`@Environment(AppEnvironment.self)`), which avoids writing an `EnvironmentKey` with a
`defaultValue` — impossible to supply for a `@MainActor` type from a `nonisolated` static
under Swift 6.

## Reactivity without `@Query`

The obvious way to show SwiftData in SwiftUI is `@Query` in the view. It's two lines, and it
welds the view layer to the store: the filtering and deletion logic has to live in the view
too, and none of it can be tested without SwiftUI.

Instead, repositories expose `AsyncStream`s:

```swift
func observeNotes() -> AsyncStream<[Note]>
func observeTasks(noteID: UUID?) -> AsyncStream<[GeneratedTask]>
```

Each repository keeps its live consumers' continuations, yields the current contents on
subscribe, and re-yields after every write. `onTermination` removes a continuation when its
consumer is cancelled, so nothing leaks. View models consume them in `for await` loops
started from `.task {}`, which SwiftUI cancels when the view disappears.

### The shared change broadcaster

Two repositories write to the same `ModelContext`, and their data is linked: deleting a note
cascades to its summary, tasks and conversation. If each repository only republished after
its *own* writes, deleting a note through `NoteRepository` would leave `AIRepository`
publishing rows that no longer exist.

`StoreChangeBroadcaster` is one shared signal. Any write wakes every listener; each
repository re-reads its own slice and republishes. Deliberately coarse — at this scale the
re-read costs microseconds, and precision would buy nothing but bookkeeping.

### When *not* to observe

The Ask transcript is the one list that isn't reactive, and the reason is a real bug
avoided. The in-flight answer lives in `streamingText` until it completes, so a reactive
transcript would clear the draft and receive the persisted turn as two separate updates —
one frame showing neither, which reads as a flicker. `AskNoteViewModel` loads history once
and appends locally, making it a single atomic update. That's safe *specifically* because
nothing else in the app writes chat turns.

## Concurrency

Swift 6 language mode, `SWIFT_STRICT_CONCURRENCY = complete`, and
`SWIFT_DEFAULT_ACTOR_ISOLATION = nonisolated` so isolation is stated rather than inferred.

- **UI-facing types are `@MainActor`**: view models, repositories, the settings store, the
  router, the composition root.
- **Values that cross boundaries are `Sendable`**: every domain model, `AppError`,
  `AICapability`, `AIRunOptions`, `AppClock`.
- **The AI engine is `nonisolated`.** `FakeAIService` is a stateless `Sendable` struct
  taking a `Sendable` `Note`, so the NaturalLanguage analysis runs off the main actor and
  only finished text comes back to be stored.

### Cancellation

One chain, used everywhere:

```
view disappears / Stop tapped
  → Task.cancel()
    → for await returns nil, stream terminates
      → AsyncStream.onTermination fires
        → producing task cancelled → Task.sleep throws → loop exits
```

Cancellation is cooperative, so the statements *after* the loop still run — which is how a
stopped answer commits the partial text it had already streamed. It is also a trap: a cancelled
loop ends without an error, so anything that must be complete, like a summary, calls
`Task.checkCancellation()` before it is saved.

## Navigation

`Route` (push destinations) and `SheetRoute` (modal destinations) are separate enums,
because presenting and pushing are different operations. Each tab owns a `Router` and its
own `NavigationStack`, so tab histories stay independent.

Routes carry IDs, never model objects, so a route stays valid across a reload and could be
persisted or deep-linked. One `navigationDestination(for: Route.self)` maps a route to a
screen, which is also where view models are constructed — the deepest point that still has
the environment before the destination's `@State` initialises.

## The AI boundary

`AIService` is one protocol: `run` returns a stream that can fail, and `findTasks` returns the tasks
of a note at once, with quotes and dates. Three types
conform to it: `FakeAIService` answers on the device, `RemoteAIService` asks the NoteMind
server, and `SwitchingAIService` holds both and picks one. Above it only the choice of the user
is known (`AIEngine`), and each piece of an answer says who gave it (`AnswerSource`).

`docs/AI_ENGINE.md` covers the algorithms, the stream of the server, the rules for the fallback,
and why an API key must never ship in a client.

## Login

`LoginStore` is the one place that knows who is logged in: the tokens in the Keychain, the name
and email in `UserDefaults`. It is `@Observable`, so `RootView` shows the login screen from its
state and nobody has to navigate. A build without a server address has the state `noServer` and
no login at all.

When the *server* ends a login, there can be an unsaved note on the screen. So the app stays
alive behind the login screen, and is there again when the same user is back. An open sheet
closes, because it would lie above the login screen.

`NoteMindAPI` is an `actor`, because all requests share one refresh of the tokens.

## Notes in the account

With a login the server has the notes, and the device keeps a copy to read. There is no two-way
sync, so there are no conflicts to solve:

- **A login** first uploads the notes that were never in an account, then fetches all notes, and
  only then counts as done. If one of these steps fails, nobody is logged in and nothing is lost.
- **A change** goes to the server, and after its OK to the store on the device. Without a connection
  it is refused with a message, and the text stays in the editor.
- **A change on another phone** shows at the next login.

`ServerFirstNoteRepository` does this behind the same `NoteRepository` protocol. It wraps
`SwiftDataNoteRepository`, so the screens and use cases don't know about it. Without a login it only
passes the calls on. Its request runs in a task of its own, because leaving the screen must not stop
a save between the server and the device.

Two details that are easy to break:

- **The id of the server is kept as it came** (`NoteEntity.serverID`). `UUID.uuidString` has capital
  letters, Android writes small ones, and the server sees two different notes.
- **A new note keeps its id when saving fails**, so the next try can't make a second note.

Tasks, tags, summaries and conversations are only on the device.

## Voice notes

`VoiceNoteViewModel` goes from recording to writing to checking, one `Step` at a time.
`VoiceRecorder` hides AVFoundation, so the steps are tested without a microphone, and
`VoiceRepository` sends the file with `NoteMindAPI.sendFile`. That waits longer than other calls,
because the server works on it for up to 60 seconds.

- **Only the server can do this.** With the engine on the device, the screen points to Settings.
- **Making a recorder touches nothing.** SwiftUI may build a view model again for a screen that is
  open, and that one must not delete the file of a running recording.
- **Leaving the app or a phone call ends the recording, and sends nothing.** The user decides after
  coming back.
- **iOS asks for the microphone once.** After a no, only the Settings app can change it.

The original words are saved with the note (`NoteEntity.transcript`). An edit keeps them, and no AI
and no search reads them.

## Error handling

`AppError` is the single user-facing error type; every layer maps into it. Screens model
their states explicitly — including the ones that are easy to forget, like
`NoteDetailState.missing` for a note deleted while its detail screen is open.

An AI failure sets a separate `aiFailure` rather than the screen's `state`, because a failed
summary shouldn't replace a perfectly good note with an error screen. It also says whether
trying again makes sense, and whether the device can answer instead.

`ServerError` turns the codes of the server into words, and decides when the device takes over.

## SwiftData → Core Data

SwiftData is a Swift-native layer over the same Core Data stack, so the mapping is direct:

| SwiftData | Core Data |
|---|---|
| `@Model` class | `NSManagedObject` subclass + entity description |
| `ModelContainer` | `NSPersistentContainer` |
| `ModelContext` | `NSManagedObjectContext` |
| `@Query` | `NSFetchRequest` + `NSSortDescriptor`, via a fetched-results controller |
| `FetchDescriptor` + `#Predicate` | `NSFetchRequest` + `NSPredicate` |
| `@Relationship(deleteRule:)` | Relationship delete rule |
| `context.save()` | `context.save()` |

Because the app depends only on the repository protocols, replacing the SwiftData
implementation with a Core Data one would not change a single view or view model.

## Folder structure

```
NoteMind/
├── App/          NoteMindApp, RootView, DemoLibrary (DEBUG only)
├── Core/
│   ├── AI/           AIService, FakeAIService, Summarizer, TaskExtractor, NoteQA, Streamer
│   ├── Common/       AppError, AppClock, String/Date extensions
│   ├── DesignSystem/ Theme + components
│   ├── Navigation/   Route, SheetRoute, AppTab, Router
│   ├── Persistence/  PersistenceController, @Model types, StoreChangeBroadcaster
│   └── Storage/      SettingsStore
├── Data/
│   ├── Mapper/       Entity → domain
│   └── Repository/   SwiftDataNoteRepository, SwiftDataAIRepository
├── DI/           AppEnvironment
├── Domain/
│   ├── Model/        Note, Tag, NoteSummary, GeneratedTask, ChatMessage, preferences
│   ├── Repository/   NoteRepository, AIRepository
│   └── UseCase/      One type per intent
└── Feature/      NotesList, NoteEditor, NoteDetail, AskNote, AskMyNotes, Tasks, Tags, Settings, Login
```

The Xcode project uses a file-system synchronized group, so folders appear and compile as
soon as they exist on disk — there is no `project.pbxproj` edit per file.
