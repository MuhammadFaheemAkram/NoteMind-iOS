# NoteMind

A SwiftUI notes app with an **AI assistant**. Write a note, and NoteMind can summarize it
into key points, pull the action items out of it with their dates, and answer questions about it
or about all your notes at once — with the answer streaming in piece by piece. Two engines can answer: one on the device, which works
offline and sends nothing, and a real language model behind the NoteMind server. The app
ships no API keys.

> **About the two engines:** the one on the device is the default. It is a rule-based /
> heuristic engine built on Apple's first-party **NaturalLanguage** framework (sentence
> segmentation, keyword salience, lemmatisation) — **not** a large language model. The *real
> AI* is one: when you choose it in Settings, the text of a note goes to the NoteMind server
> and from there to Google Gemini, but only when you use the assistant on that note. Both sit
> behind the same `AIService` protocol. `docs/AI_ENGINE.md` explains both, and why API keys
> must never ship in a client.

---

## Status

✅ **Version 1.0 — complete.** Since then: accounts that keep the notes, the real AI, tasks with
dates and questions about all notes (see the [changelog](CHANGELOG.md)). 311 tests, zero
dependencies.

Built in six documented phases, each with its own write-up in `docs/`:

| Phase | Scope | Write-up |
|---|---|---|
| 1 | Foundation — config, design system, DI, routing, tab shell | [PHASE_1](docs/PHASE_1_SUMMARY.md) |
| 2 | Notes CRUD + editor (SwiftData, search, tags) | [PHASE_2](docs/PHASE_2_SUMMARY.md) |
| 3 | On-device AI — summarize + extract tasks | [PHASE_3](docs/PHASE_3_SUMMARY.md) |
| 4 | Streaming ask-your-notes | [PHASE_4](docs/PHASE_4_SUMMARY.md) |
| 5 | Tasks, tags, search polish, settings | [PHASE_5](docs/PHASE_5_SUMMARY.md) |
| 6 | Documentation & CI | [PHASE_6](docs/PHASE_6_SUMMARY.md) |

---

## Screenshots

| Notes | Summary | Ask |
|---|---|---|
| ![Notes list](docs/screenshots/01-notes-list.png) | ![Summary](docs/screenshots/02-note-detail.png) | ![Ask](docs/screenshots/04-ask-note.png) |

| Tasks | Tags | Settings |
|---|---|---|
| ![Tasks](docs/screenshots/05-tasks.png) | ![Tags](docs/screenshots/07-tags.png) | ![Settings](docs/screenshots/06-settings.png) |

More — including the editor, the extracted-tasks panel and dark mode — in
[docs/SCREENSHOTS.md](docs/SCREENSHOTS.md), which also documents how to regenerate them
reproducibly from a seeded demo library.

---

## Features

- **Notes** — create, edit, delete and tag notes; search and filter by tag
- **Two engines** — on this device, or a real AI behind the NoteMind server; every answer says
  who gave it
- **Summarize** — the key points of any note
- **Extract tasks** — action items pulled out of a note, checkable and re-runnable; with the real
  AI also the day they are due
- **Voice notes** — talk for up to three minutes, in Urdu, English or both. The real AI writes the
  note, and you check it next to your own words before it is saved
- **Ask my notes** — a tab for questions about all notes, with the notes the answer came from, and
  a thumb up or down (only with a login, and only after you switch it on)
- **Ask one note** — a chat-style sheet whose answer streams in, from the text of the note
  only, with a Stop button that genuinely cancels the work, also on the server
- **Tasks** — every generated task across all notes, grouped by source note, with per-note progress
- **Tags** — rename, recolour and remove tags, with usage counts
- **Account** — sign up and log in, with the tokens in the Keychain (only in a build with a
  server address). The notes are saved in the account and come back at the next login, also from
  the Android app. The account can be deleted in Settings
- **Settings** — appearance, who answers, summary length, typing speed, clear AI history
- **Offline** — all notes can be read, and the engine on the device takes over when the server
  can't be reached. With an account, a change needs a connection: it goes to the server first

## Tech stack

| Area | Choice |
|---|---|
| Language | Swift 6 (Swift 6 language mode, `SWIFT_STRICT_CONCURRENCY = complete`) |
| Minimum iOS | 17.0 |
| UI | SwiftUI only |
| State | Observation (`@Observable`, `@State`, `@Environment`) |
| Concurrency | `async/await`, `Task`, `AsyncStream`, `@MainActor`, `Sendable` |
| Persistence | SwiftData (`@Model`, `ModelContainer`) |
| Preferences | `UserDefaults` behind `SettingsStore` |
| Network | `URLSession` with server-sent events, no library |
| Login | JWT tokens in the Keychain, renewed by one shared request |
| AI | Apple **NaturalLanguage** or the NoteMind server, behind one streaming `AIService` protocol |
| DI | Protocol-based constructor injection, single composition root |
| Testing | Swift Testing (`@Test` / `#expect`) |
| Dependencies | None — first-party frameworks only |

## Architecture

Layered, unidirectional, and testable end to end. Views are near-stateless and send intents
to `@Observable` view models; view models call use cases; use cases talk to repository
*protocols*; the data layer maps between SwiftData models and domain models.

```
┌──────────────────────────────────────────────────────────────┐
│  Feature (SwiftUI Views)                                     │
│      ↓ intents            ↑ read-only state                  │
│  @Observable ViewModel (@MainActor)                          │
└──────────────────────────────────────────────────────────────┘
                    ↓ calls               ↑ domain models
┌──────────────────────────────────────────────────────────────┐
│  Domain  —  UseCases · Repository protocols · Models         │
└──────────────────────────────────────────────────────────────┘
                    ↓ implemented by
┌──────────────────────────────────────────────────────────────┐
│  Data  —  Repository impls · Mappers                         │
└──────────────────────────────────────────────────────────────┘
                    ↓ reads / writes
┌──────────────────────────────────────────────────────────────┐
│  Core  —  SwiftData store · AIService · SettingsStore        │
└──────────────────────────────────────────────────────────────┘
```

Text data-flow for a typical AI action:

```
NoteDetailView
   → NoteDetailViewModel.summarize()
      → SummarizeNoteUseCase
         → AIRepository
            → AIService.run(.summarize, on: note)  ──▶ AsyncThrowingStream<AIPiece>
            → SwiftData (persist the summary)
         ← domain NoteSummary
      ← view model appends each streamed chunk
   ← view re-renders as state changes
```

Rules the codebase holds itself to:

1. Views hold no business logic; view models expose read-only state.
2. Repositories are protocols in `Domain/`, implemented in `Data/`.
3. `@Model` (persistence), domain `struct` and DTO types stay separate, with mappers between.
4. SwiftData is the single source of truth; the UI observes it rather than being pushed to.
5. Navigation is type-safe (`Route` enum + `navigationDestination`); detail screens are
   never tab roots.
6. Every async surface models **loading / empty / success / error** explicitly.
7. UI-facing types are `@MainActor`; shared value types are `Sendable`.

## Folder structure

```
NoteMind/
├── App/                    NoteMindApp, RootView (tab shell + route resolution)
├── Core/
│   ├── Common/             AppError, AppClock, String/Date extensions
│   ├── DesignSystem/       Theme tokens + reusable components
│   ├── AI/                 AIService, FakeAIService (on the device), RemoteAIService (the real
│   │                       AI), SwitchingAIService (picks), Summarizer, TaskExtractor, NoteQA
│   ├── Network/            ServerConfig, ServerError
│   ├── Persistence/        PersistenceController, entities, StoreChangeBroadcaster
│   ├── Storage/            SettingsStore
│   └── Navigation/         Route, SheetRoute, AppTab, Router
├── Domain/
│   ├── Model/              Note, Tag, NoteSummary, GeneratedTask, ChatMessage, …
│   ├── Repository/         NoteRepository, AIRepository protocols
│   └── UseCase/            Notes, tags, search, summarize, extract, tasks, ask
├── Data/                   SwiftData repositories + mappers
│   ├── Remote/             NoteMindAPI (requests, streams, token refresh), AccountNotes
│   └── Account/            LoginStore, TokenVault (Keychain)
├── Feature/
│   ├── NotesList/  NoteEditor/  NoteDetail/  Tags/
│   ├── AskNote/            Streaming Q&A sheet about one note
│   ├── AskMyNotes/         Questions about all notes, with sources
│   ├── Login/
│   ├── Tasks/
│   └── Settings/
└── DI/                     AppEnvironment (composition root)

Config/                     Server address (.xcconfig) and Info.plist per configuration
NoteMindTests/              Swift Testing suites mirroring the above
└── Contract/               What the real server sends, recorded. Copied, never edited
docs/                       Architecture, testing and learning docs
```

## Design system

All spacing, radii, colours, typography and animation live in `Theme`. Components so far:
`NMButton`, `TagChip`, `SearchField`, `NoteCard`, `AIActionBar`, `SummaryPanel`, `TaskRow`,
`StreamingBubble`, `LoadingView`, `ErrorView`, `EmptyStateView`.
Colours are built from system colours, so light mode, dark mode and increased contrast work
without a second palette; every font is a relative system style, so Dynamic Type scales the
whole UI.

## How to run

Requires **Xcode 26 or newer** and an iOS 17+ simulator or device.

```bash
open NoteMind.xcodeproj
```

Select the **NoteMind** scheme and run (⌘R). No package resolution and no API keys — the app
has zero third-party dependencies. A fresh clone has no server address: the app then has no
login, and the engine on the device answers everything.

### With a server

```bash
cp Config/Local.xcconfig.example Config/Local.xcconfig
```

Put the address of your NoteMind server in that file and build again. Git ignores it. The app
then asks for a login. A debug build may use plain `http` for a server on your own computer; a
release build only uses `https`.

From the command line:

```bash
xcodebuild build -scheme NoteMind -destination 'platform=iOS Simulator,name=iPhone 17'
```

## The engine on the device

It is called `FakeAIService`, because it fakes the *illusion of a language model* — the
analysis itself is real. It produces its output from the note's own text:

- **Summarize** ranks the note's sentences by lemma-frequency salience (via `NLTokenizer`
  and `NLTagger`) and returns the best few in document order. Because it *selects* rather
  than *writes*, it cannot invent anything — a test asserts every point appears verbatim in
  the source.
- **Extract Tasks** reads checkbox lines, marker words (`TODO:`, "need to", …) and
  imperative-mood sentences. It tells "Ship the editor" from "We agreed to ship the editor"
  by checking that the opening verb equals its own lemma, which is true only of base forms.
- **Ask** reduces your question to its meaningful words, weights them by how diagnostic each
  one is across the note's sentences, and answers with the best-matching sentences. When
  nothing matches it says so — it cannot fabricate, because the only text it can emit is
  text the note already contains.

Its results come as a stream with an artificial inter-chunk delay, through the same interface
as the real AI. `docs/AI_ENGINE.md` covers the algorithms, the streams, the real AI and the
rules for when the device takes over.

## Local persistence

SwiftData (`@Model`) stores notes, tags, summaries, generated tasks and per-note chat
turns. All AI output cascade-deletes with its note. With an account the server has the notes, and
this store is a copy to read (see [ARCHITECTURE.md](docs/ARCHITECTURE.md#notes-in-the-account)). Views never touch the store directly and never use `@Query` —
`SwiftDataNoteRepository` maps `@Model` objects to plain `Sendable` domain structs and
publishes changes as an `AsyncStream`, so the UI stays reactive while persistence stays
replaceable.

**SwiftData → Core Data note.** SwiftData is a Swift-native layer over the same Core Data
stack, so the mapping is direct: a `@Model` class is an `NSManagedObject` subclass plus its
entity description; `ModelContainer` is `NSPersistentContainer`; `ModelContext` is
`NSManagedObjectContext`; `@Query` is an `NSFetchRequest` with `NSSortDescriptor`s, wired to
a fetched-results controller; `context.save()` is unchanged. Relationship rules
(`@Relationship(deleteRule:)`) map to the delete rules on a Core Data relationship. Because
the app only depends on the repository protocols, replacing the SwiftData implementation
with a Core Data one would not change a single view or view model.

## Testing

Swift Testing throughout — **311 tests in a few seconds**, without a network.

```bash
xcodebuild test -scheme NoteMind -destination 'platform=iOS Simulator,name=iPhone 17'
```

The AI engine and search are pure functions, so those suites need no store, no actor and no
async. Repositories run against a real in-memory `ModelContainer` rather than a fake — a fake
would have passed happily while the real SwiftData code crashed. View models are driven
through the real repositories, covering the whole reactive path including streaming,
cancellation and partial-answer persistence.

Every wait in an async test is bounded, so a stalled stream fails an assertion instead of
hanging the run. [docs/TESTING.md](docs/TESTING.md) has the strategy and the traps that
shaped it.

## Documentation

**Start here**

| Doc | Contents |
|---|---|
| [ARCHITECTURE.md](docs/ARCHITECTURE.md) | Layers, reactivity without `@Query`, concurrency, the SwiftData→Core Data mapping |
| [AI_ENGINE.md](docs/AI_ENGINE.md) | The engine on the device, the real AI, and who answers when |
| [TESTING.md](docs/TESTING.md) | Strategy, bounded async waits, and the traps that shaped them |
| [SCREENSHOTS.md](docs/SCREENSHOTS.md) | Every screen, and how to regenerate the set |

**Learning material**

| Doc | Contents |
|---|---|
| [LEARNING_NOTES.md](docs/LEARNING_NOTES.md) | Every iOS/Swift concept used, and why it's there |
| [INTERVIEW_NOTES.md](docs/INTERVIEW_NOTES.md) | Questions this codebase can answer concretely |
| [ROADMAP.md](docs/ROADMAP.md) | What 1.1 would contain, and what's deliberately out of scope |
| `docs/PHASE_1_SUMMARY.md` … `PHASE_6_SUMMARY.md` | The build, phase by phase, with the bugs found along the way |

**Project**

[CONTRIBUTING.md](CONTRIBUTING.md) · [CHANGELOG.md](CHANGELOG.md) ·
[SECURITY.md](SECURITY.md) · [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md)

## Roadmap

[docs/ROADMAP.md](docs/ROADMAP.md) covers what comes after 1.0 — a UI smoke test to close the
one gap unit tests can't see, stale-output markers, predicate-backed search and richer retrieval
via on-device embeddings.

## License

MIT — see [LICENSE](LICENSE).
