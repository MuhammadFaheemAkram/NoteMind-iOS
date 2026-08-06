# NoteMind

A SwiftUI notes app with an **on-device AI assistant**. Write a note, and NoteMind can
summarize it into key points, pull the action items out of it, and answer questions about
it — with the answer streaming in token by token. Everything runs locally: the app works
fully offline, sends nothing anywhere, and ships no API keys.

> **About the "AI":** NoteMind's assistant is *simulated on-device*. It is a rule-based /
> heuristic engine built on Apple's first-party **NaturalLanguage** framework (sentence
> segmentation, keyword salience, lemmatisation) — **not** a large language model. It sits
> behind an `AIService` protocol and streams its output through `AsyncStream<String>`, so a
> real LLM or backend can be dropped in later without touching a single view.
> `docs/AI_ENGINE.md` explains exactly how, and why API keys must never ship in a client.

---

## Status

🚧 **Phase 2 of 6 complete** — notes now persist in SwiftData with tags, search and a full
editor. The AI engine and the streaming Q&A land in the phases below.

| Phase | Scope | State |
|---|---|---|
| 1 | Foundation — config, design system, DI, routing, tab shell | ✅ Done |
| 2 | Notes CRUD + editor (SwiftData, search, tags) | ✅ Done |
| 3 | On-device AI — summarize + extract tasks | ⏳ Planned |
| 4 | Streaming ask-your-notes | ⏳ Planned |
| 5 | Tasks, tags, search polish, settings | ⏳ Planned |
| 6 | Documentation & CI | ⏳ Planned |

---

## Features

- **Notes** — create, edit, delete and tag notes; search and filter by tag
- **Summarize** — extractive key points from any note, generated on-device *(Phase 3)*
- **Extract tasks** — action items pulled out of a note and collected in one place *(Phase 3)*
- **Ask your notes** — a chat-style sheet whose answer streams in, with a Stop button that
  genuinely cancels the work *(Phase 4)*
- **Tasks** — every generated task across all notes, grouped by source note *(Phase 5)*
- **Settings** — appearance, streaming speed, summary length, clear AI history *(appearance
  in Phase 1, rest in Phase 5)*
- **Offline first** — no network code anywhere in the app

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
| AI | Apple **NaturalLanguage**, behind an `AIService` protocol *(Phase 3)* |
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
            → AIService.run(.summarize, on: note)  ──▶ AsyncStream<String>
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
│   ├── AI/                 AIService, FakeAIService, Summarizer, …   (Phase 3)
│   ├── Persistence/        PersistenceController, NoteEntity, TagEntity
│   ├── Storage/            SettingsStore
│   └── Navigation/         Route, SheetRoute, AppTab, Router
├── Domain/
│   ├── Model/              Note, Tag, AppAppearance
│   ├── Repository/         NoteRepository protocol
│   └── UseCase/            Observe/Get/Create/Update/Delete/Search, tags
├── Data/                   SwiftDataNoteRepository + mappers
├── Feature/
│   ├── NotesList/  NoteEditor/  NoteDetail/
│   ├── AskNote/            Streaming Q&A sheet                       (Phase 4)
│   ├── Tasks/
│   └── Settings/
└── DI/                     AppEnvironment (composition root)

NoteMindTests/              Swift Testing suites mirroring the above
docs/                       Architecture, testing and learning docs
```

## Design system

All spacing, radii, colours, typography and animation live in `Theme`. Components so far:
`NMButton`, `TagChip`, `SearchField`, `NoteCard`, `LoadingView`, `ErrorView`, `EmptyStateView`.
Later phases add `AIActionBar`, `SummaryPanel`, `StreamingBubble` and `TaskRow`.
Colours are built from system colours, so light mode, dark mode and increased contrast work
without a second palette; every font is a relative system style, so Dynamic Type scales the
whole UI.

## How to run

Requires **Xcode 16 or newer** (developed on Xcode 26) and an iOS 17+ simulator or device.

```bash
open NoteMind.xcodeproj
```

Select the **NoteMind** scheme and run (⌘R). No package resolution, no API keys, no
configuration files — the app has zero third-party dependencies and no network layer.

From the command line:

```bash
xcodebuild build -scheme NoteMind -destination 'platform=iOS Simulator,name=iPhone 17'
```

## Demo data & the fake AI

There is no network layer to fake. What *is* faked is the assistant: `FakeAIService` is the
default `AIService` implementation and produces its output on-device from the note's own
text, with an artificial inter-chunk delay so the streaming UI behaves like a real one.
`docs/AI_ENGINE.md` covers the algorithms and the swap-in path for a real backend.

## Local persistence

SwiftData (`@Model`) stores notes and tags today; generated tasks and per-note chat turns join
the schema in Phases 3 and 4. Views never touch the store directly and never use `@Query` —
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

Swift Testing throughout, with protocol fakes and an in-memory `ModelContainer` for
persistence tests.

```bash
xcodebuild test -scheme NoteMind -destination 'platform=iOS Simulator,name=iPhone 17'
```

Phase 2 brings the suite to 69 tests: repository CRUD, ordering, tag reuse and stream
broadcasting against an in-memory container; the pure search use case; and all three note
view models. See `docs/TESTING.md` *(Phase 6)* for the full strategy.

## Documentation

| Doc | Contents |
|---|---|
| `docs/PHASE_1_SUMMARY.md` | Foundation — what was built and the concepts behind it |
| `docs/PHASE_2_SUMMARY.md` | Notes CRUD, SwiftData, the repository and reactive streams |
| `docs/AI_ENGINE.md` | How the on-device assistant works; swapping in a real LLM *(Phase 3–4)* |
| `docs/ARCHITECTURE.md` | Layer-by-layer architecture *(Phase 6)* |
| `docs/TESTING.md` | Testing strategy *(Phase 6)* |
| `docs/LEARNING_NOTES.md` | Every iOS/Swift concept used *(Phase 6)* |
| `docs/INTERVIEW_NOTES.md` | Interview Q&A tailored to this app *(Phase 6)* |
| `docs/ROADMAP.md` | What comes next *(Phase 6)* |

## Screenshots

_Added in `docs/SCREENSHOTS.md` once the notes and AI screens land._

## Roadmap

See the phase table above; `docs/ROADMAP.md` (Phase 6) covers what would come after 1.0 —
real LLM integration behind the existing protocol, share-sheet capture, widgets and
Spotlight indexing.

## License

MIT — see [LICENSE](LICENSE) *(added in Phase 6)*.
