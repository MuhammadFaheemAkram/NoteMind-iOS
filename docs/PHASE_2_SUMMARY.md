# Phase 2 — Notes CRUD + Editor

## Phase Goal

Phase 1 built a shell with nothing in it. This phase gives NoteMind its subject matter:
notes that persist, can be tagged, searched, edited and deleted — and that the UI observes
rather than polls.

The architectural problem being solved is *how data reaches the screen*. The easy answer in
SwiftUI is `@Query` directly in a view: two lines, works immediately, and permanently welds
the view layer to SwiftData. The moment you want to test that view's logic, run the same
logic in a widget, or swap the store, you can't. So this phase puts a repository protocol
between the two and gives it a **reactive** interface — the view still updates automatically
on every write, but it has no idea a database is involved.

It also establishes the model separation the rest of the app depends on: a `@Model` class
for persistence, a plain `Sendable` struct for the domain, and an explicit mapper between
them. Phase 3's AI engine runs off the main actor over `Note` values; that is only possible
because `Note` is a value type and not a managed object.

## What Was Implemented

**Persistence (SwiftData)**
- `NoteEntity` and `TagEntity` `@Model` classes with a many-to-many relationship.
- `PersistenceController` owns the `Schema` and builds on-disk or in-memory containers.
- `AppEnvironment.live()` falls back to an in-memory store if the database can't be opened,
  and Settings shows a warning row rather than the app silently losing writes.

**Domain**
- `Note` and `Tag` value types, both `Sendable`.
- `NoteRepository` protocol — observation, CRUD, and tag creation.
- Use cases: `ObserveNotesUseCase`, `GetNoteUseCase`, `CreateNoteUseCase`, `UpdateNoteUseCase`,
  `DeleteNoteUseCase`, `ObserveTagsUseCase`, `AddTagUseCase`, and `SearchNotesUseCase`.

**Data**
- `SwiftDataNoteRepository` — the only type that touches `ModelContext`.
- `NoteMapper` / `TagMapper` — explicit entity → domain conversion.

**Features**
- **Notes List** — search field, horizontal tag filter, note cards, swipe-to-delete, and
  distinct empty states for "no notes yet" versus "no matches".
- **Note Editor** — title field, `TextEditor` body with a placeholder, tag toggling, inline
  tag creation, explicit Save, and an error alert.
- **Note Detail** — rendered note with tags and timestamps, an Edit/Delete menu, a delete
  confirmation, and a placeholder panel where Phase 3's AI actions will go.

**Design system** — added `NoteCard`. Removed `PlaceholderScreen`, which existed only to
stand in for these screens.

**Tests** — the suite grows from 13 to **69** cases: the repository against an in-memory
container, the pure search use case, and all three view models.

## iOS / Swift Concepts Demonstrated

**SwiftData `@Model` and relationships.** `NoteEntity` and `TagEntity` are macro-annotated
classes; the macro generates the entity description and change tracking. The many-to-many
link is declared once with `@Relationship(inverse: \TagEntity.notes)` and SwiftData derives
the other side. The default nullify delete rule is what we want: deleting a note leaves its
tags in the library for other notes.

**Why the body property is called `noteBody`.** `body` is fine on the domain struct but
invites confusion on a type that a SwiftUI file might also touch, so the entity uses
`noteBody` and the mapper renames it. Mapping is the place to absorb that kind of
persistence-side naming.

**A `ModelContext` does not keep its `ModelContainer` alive.** The repository originally
stored only `container.mainContext`. That worked in the app — `AppEnvironment` holds the
container in a `let` — and hard-crashed (`EXC_BREAKPOINT` inside SwiftData) in every test,
because the test factory built the container as a local and returned only the repository.
The container deallocated on return and left the repository holding a dangling
`mainContext`, which trapped on the first insert. `mainContext` is *owned by* the container,
so anything that holds the context must hold the container too. The fix is one stored
property; the lesson is that a dependency graph which happens to keep something alive in the
app won't necessarily do so in a test.

**`localizedStandardCompare` never returns `.orderedSame` across case.** Duplicate-tag
detection used it and silently created "Work" and "work" as separate tags. That comparison
applies `.forcedOrdering` to guarantee a strict total order, which is right for *sorting*
and wrong for equality. Equality checks want an explicit
`compare(_:options:[.caseInsensitive, .diacriticInsensitive], range:locale:)`. The sibling
API `localizedStandardContains`, used by search, is unaffected — it's a containment test,
not an ordering one.

**`ModelContainer` vs `ModelContext`.** The container owns the schema and the store file and
is `Sendable`. The context is a unit of work — not `Sendable`, bound to whichever actor
created it. This is the single most important fact about using SwiftData under Swift 6, and
it is why the repository is `@MainActor`.

**In-memory containers for tests.** `ModelConfiguration(isStoredInMemoryOnly: true)` gives
each test a private store with no disk I/O and no shared state, so the tests exercise real
SwiftData rather than a fake's approximation of it.

**`AsyncStream` as a reactive interface.** `observeNotes()` returns an `AsyncStream<[Note]>`.
The repository keeps each consumer's continuation in a dictionary, yields the current
contents immediately on subscribe, and re-yields after every mutation. `onTermination`
removes the continuation when the consuming task is cancelled, so nothing leaks. This is the
same primitive Phase 4 uses to stream AI output token by token.

**Structured concurrency in a view model.** `NotesListViewModel.start()` is called from
SwiftUI's `.task {}`, which cancels it when the view disappears. It consumes the notes
stream in a `for await` loop and spawns one child `Task` for the tags stream, cancelled by a
`defer`. Cancelling the outer task ends the `for await` and tears the child down with it —
no manual lifecycle bookkeeping.

**`@Observable` + `didSet`.** `query` and `selectedTagID` re-filter in their property
observers. The Observation macro preserves property observers on the underlying storage, so
`viewModel.query = "x"` both notifies SwiftUI and triggers the filter.

**Explicit state enums.** `NotesState` and `NoteDetailState` name every case the screen can
be in. `NoteDetailState.missing` exists because a note can be deleted while its detail
screen is open — the stream reports it and the screen says so instead of showing stale text.

**`@State` holding a view model.** Each feature view takes its view model in `init` and
stores it with `State(wrappedValue:)`. SwiftUI keeps the first instance across re-renders, so
the view model survives while the parent's `body` re-runs.

**Pure functions where possible.** `SearchNotesUseCase` takes an array and returns an array.
No store, no actor, no async — ten tests run in microseconds.

## Data Flow

```
User types in SearchField
   → NotesListViewModel.query didSet
      → SearchNotesUseCase(notes: allNotes, query:, tagID:)
      → state = .loaded([Note]) | .empty
   → view re-renders

User taps Save in the editor
   → NoteEditorViewModel.save()
      → CreateNoteUseCase / UpdateNoteUseCase
         → SwiftDataNoteRepository
            → ModelContext insert/update → context.save()
            → broadcast(): re-fetch, yield to every AsyncStream continuation
   → NotesListViewModel's `for await` resumes with the new array
   → NoteDetailViewModel's `for await` resumes and re-renders the same note
   → editor sets didSave, view pops
```

The important property: the editor never tells the list to refresh. Both are consumers of
the same stream, and the store is the single source of truth.

```
SwiftUI View → @Observable ViewModel → UseCase → NoteRepository (protocol)
                                                      ↓
                                        SwiftDataNoteRepository (@MainActor)
                                                      ↓
                                        ModelContext → NoteEntity / TagEntity
                                                      ↓
                                        NoteMapper → Note / Tag  ──▶ back up as AsyncStream
```

## Important Files Added

| File | Purpose |
|---|---|
| `NoteMind/Domain/Model/Note.swift` | Domain note value type |
| `NoteMind/Domain/Model/Tag.swift` | Domain tag value type |
| `NoteMind/Domain/Repository/NoteRepository.swift` | Storage contract the domain depends on |
| `NoteMind/Domain/UseCase/NoteUseCases.swift` | Observe / get / create / update / delete |
| `NoteMind/Domain/UseCase/TagUseCases.swift` | Observe tags; add a tag with the next palette swatch |
| `NoteMind/Domain/UseCase/SearchNotesUseCase.swift` | Pure text + tag filtering |
| `NoteMind/Core/Persistence/NoteEntity.swift` | SwiftData model for a note |
| `NoteMind/Core/Persistence/TagEntity.swift` | SwiftData model for a tag |
| `NoteMind/Core/Persistence/PersistenceController.swift` | Schema and `ModelContainer` factory |
| `NoteMind/Data/Mapper/NoteMapper.swift` | Entity → domain conversion for notes and tags |
| `NoteMind/Data/Repository/SwiftDataNoteRepository.swift` | The only `ModelContext` user in the app |
| `NoteMind/Core/DesignSystem/Components/NoteCard.swift` | List row: title, snippet, chips, timestamp |
| `NoteMind/Feature/NotesList/NotesListViewModel.swift` | List state, search, tag filter, delete |
| `NoteMind/Feature/NoteEditor/NoteEditorViewModel.swift` | New/edit mode, tag selection, save |
| `NoteMind/Feature/NoteEditor/NoteEditorView.swift` | Title, tags and body editing UI |
| `NoteMind/Feature/NoteDetail/NoteDetailViewModel.swift` | Observes one note; handles deletion |
| `NoteMind/Feature/NoteDetail/NoteDetailView.swift` | Read view + AI panel placeholder |
| `NoteMindTests/Support/TestSupport.swift` | `FixedClock` and in-memory repository factory |
| `NoteMindTests/Data/NoteRepositoryTests.swift` | CRUD, ordering, tags, observation |
| `NoteMindTests/Domain/SearchNotesUseCaseTests.swift` | Search and tag filtering |
| `NoteMindTests/Feature/NotesListViewModelTests.swift` | List states, filters, reactivity |
| `NoteMindTests/Feature/NoteEditorViewModelTests.swift` | Create, edit, tag handling |
| `NoteMindTests/Feature/NoteDetailViewModelTests.swift` | Load, external edits, deletion |

Files changed: `DI/AppEnvironment.swift` (container, repository, use cases, preview seeding),
`App/RootView.swift` (routes now resolve to real screens), `Feature/NotesList/NotesListView.swift`
(real list), `Feature/Settings/SettingsView.swift` (ephemeral-store warning).
Removed: `Core/DesignSystem/Components/PlaceholderScreen.swift`.

## Important Types Added

| Type | Kind | Responsibility | Why it lives there |
|---|---|---|---|
| `Note` / `Tag` | `struct, Sendable` | The app's vocabulary | `Domain/Model/` — depended on by every layer, depends on none |
| `NoteRepository` | `@MainActor protocol` | Names the storage operations | `Domain/Repository/` — the domain declares what it needs; data supplies it |
| `SearchNotesUseCase` | `struct, Sendable` | Filter notes by text and tag | `Domain/UseCase/` — real logic, no dependencies, trivially testable |
| `ObserveNotesUseCase` … `AddTagUseCase` | `@MainActor struct` | One intent each | `Domain/UseCase/` — view models depend on intents, not on a storage API |
| `NoteEntity` / `TagEntity` | `@Model final class` | On-disk representation | `Core/Persistence/` — infrastructure; never escapes the data layer |
| `PersistenceController` | caseless `enum` | Owns the schema; builds containers | `Core/Persistence/` — one place to register new `@Model` types |
| `NoteMapper` / `TagMapper` | caseless `enum` | Entity → domain | `Data/Mapper/` — the boundary belongs to the data layer |
| `SwiftDataNoteRepository` | `@MainActor final class` | Fetch, mutate, broadcast | `Data/Repository/` — the concrete side of the protocol |
| `NotesState` / `NoteDetailState` | `enum, Equatable` | Explicit screen states | Next to their view models |
| `NotesListViewModel` | `@MainActor @Observable` | List state and filtering | `Feature/NotesList/` |
| `NoteEditorViewModel` | `@MainActor @Observable` | Draft state and saving | `Feature/NoteEditor/` |
| `NoteDetailViewModel` | `@MainActor @Observable` | One note, observed | `Feature/NoteDetail/` |
| `FixedClock` | `final class` (tests) | Controllable "now" | `NoteMindTests/Support/` |

## Folder Structure Changes

New: `Core/Persistence/`, `Domain/Repository/`, `Domain/UseCase/`, `Data/Mapper/`,
`Data/Repository/`, `Feature/NoteEditor/`, `Feature/NoteDetail/`, `NoteMindTests/Support/`,
`NoteMindTests/Data/`, `NoteMindTests/Domain/`, `NoteMindTests/Feature/`.

Still to come: `Core/AI/` (Phase 3) and `Feature/AskNote/` (Phase 4).

## Interview Notes

**Why not just use `@Query` in the view?**
It's the fastest way to get a list on screen and the fastest way to make that list
untestable. `@Query` only works inside a `View`, so the filtering and deletion logic has to
live in the view too. Putting a repository protocol in between costs one file and buys unit
tests, a swappable store, and view models that can be exercised without SwiftUI.

**How does the UI stay reactive without `@Query`?**
The repository is the only writer, so it can re-fetch and push to `AsyncStream` continuations
after every mutation. View models consume the stream in `for await`. When two screens observe
at once — the list and an open detail — both receive the same broadcast.

**Why is the repository `@MainActor`?**
`ModelContext` is not `Sendable` and belongs to the actor that created it. The repository
uses `container.mainContext`, so pinning it to the main actor is what makes the whole thing
provably safe under Swift 6 instead of requiring `nonisolated(unsafe)` escape hatches. For a
local notes library the reads are microseconds. If a genuinely expensive operation appeared —
bulk import, full-text indexing — the fix is a `@ModelActor` background actor behind the same
protocol, and nothing above the protocol changes.

**Why separate `NoteEntity` from `Note`?**
Three reasons. `@Model` classes aren't `Sendable`, so they can't cross to a background actor —
which Phase 3's AI engine needs. They're bound to a context, so passing one around risks
faults after that context goes away. And they couple the domain to the schema: renaming a
column would otherwise ripple into every view model.

**Why is `SearchNotesUseCase` in-memory instead of a `#Predicate`?**
The dataset is local and small, and the list is already streaming. Filtering an array keeps
one reactive source of truth and avoids a store round-trip per keystroke. It also makes search
a pure function, which is why its ten tests need no container. If a library grew past what's
comfortable in memory, the swap is a predicate-backed `search()` on the repository — and
nothing above the protocol changes.

**Why no debounce on search?**
Debounce exists to avoid hammering an expensive operation. Filtering an in-memory array is
not expensive; adding a delay would only make typing feel laggy. Debounce belongs on a network
call or a predicate fetch, not here.

**How are duplicate tags prevented?**
`addTag` looks for a case- and diacritic-insensitive name match before inserting, and returns
the existing tag when it finds one. That's deliberately *not* `@Attribute(.unique)` on the
name — a unique constraint resolves conflicts with a silent upsert, which is surprising
behaviour and harder to test than an explicit lookup. It also turned out that unique
constraints crash outright against in-memory stores, so the explicit check is the only
version that works in tests too.

**What happens when a note is deleted while its detail screen is open?**
The detail view model observes the same stream. When the note stops appearing in the array,
state becomes `.missing` and the screen says the note was deleted, with a way back — rather
than showing content that no longer exists.

**How do you test an `AsyncStream` that never finishes?**
Not by awaiting its iterator inside `#expect(...)` — `next()` is `mutating`, and awaiting it
inside the macro's generated closure trips Swift's exclusive-access enforcement. The suite
uses a small `StreamProbe` reference type that consumes the stream into an array, plus a
`waitFor(count:)` that yields the main actor a bounded number of times. Every wait therefore
has an upper bound: a stream that stops delivering fails an assertion instead of hanging the
run. View models follow the same shape — run `start()` in a `Task`, `waitUntil` the expected
state, assert, cancel.

**Why do view models take use cases instead of the repository?**
So a view model's dependencies read as a list of things it can *do*. It also gives later
phases somewhere to add behaviour: `DeleteNoteUseCase` will delete the note's generated tasks
too, and no view model changes.

## Learning Checklist

- ✅ SwiftData `@Model`, `@Attribute`, `@Relationship` and inverse relationships
- ✅ `ModelContainer` vs `ModelContext`, and why the latter isn't `Sendable`
- ✅ In-memory containers for isolated tests
- ✅ Repository pattern with a protocol in the domain layer
- ✅ Entity ↔ domain mapping and why the layers stay separate
- ✅ `AsyncStream` with managed continuations as a reactive data interface
- ✅ `onTermination` for continuation cleanup
- ✅ Structured concurrency in view models: `.task {}`, child tasks, `defer` cancellation
- ✅ `@Observable` with `didSet` property observers
- ✅ Explicit state enums including deleted-while-open
- ✅ `List` with `.swipeActions`, custom row backgrounds and a plain style
- ✅ `TextEditor` with a manual placeholder, and `@FocusState`
- ✅ Testing `@Observable` view models against a real store
- ✅ Bounded waits in async tests, and why `await` inside `#expect` on a mutating iterator traps
- ✅ Object-lifetime rules around `ModelContainer` / `mainContext`
- ✅ Reading a `.ips` crash report to locate a trap inside a system framework
- □ Apple NaturalLanguage for on-device text analysis *(Phase 3)*
- □ Streaming `AsyncStream` output with cancellation *(Phase 4)*

## Future Improvements

- **Search will need a predicate eventually.** In-memory filtering is right for now and
  documented as such; the swap point is a `search()` on the repository.
- **Background writes.** Everything runs on `mainContext`. A `@ModelActor` implementation
  behind the same protocol is the upgrade if imports or indexing arrive.
- **Tag management is read-mostly.** Tags can be created and attached but not renamed,
  recoloured or deleted — that's Phase 5's tag management screen.
- **The editor saves explicitly.** Autosave with a debounce would suit a notes app better;
  explicit save was chosen because it makes the save path a single testable action. Worth
  revisiting once the AI actions give the editor more to do.
- **No undo.** SwiftData supports an undo manager; delete is currently guarded by a
  confirmation dialog instead.
- **`NoteDetailView`'s assistant panel is a placeholder** until Phase 3 replaces it with the
  real `SummaryPanel` and `AIActionBar`.
