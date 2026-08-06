# Phase 3 — On-Device AI: Summarize + Extract Tasks

## Phase Goal

This is the phase that makes NoteMind *NoteMind* rather than another notes app: a note can
now summarize itself and hand back its action items, entirely on the device.

Two problems are being solved at once, and the second is the interesting one.

The obvious problem is **the analysis**: how do you rank a note's sentences, and how do you
tell "Ship the editor" from "We agreed to ship the editor"? Apple's `NaturalLanguage`
framework does the linguistics — sentence segmentation, part-of-speech tagging,
lemmatisation — and the engine adds the scoring and the rules on top.

The harder problem is **the boundary**. The assistant here is not a language model, but the
app has to be built as though it were, or the design is a dead end. So `AIService` returns
`AsyncStream<String>` for every capability even though the on-device engine knows its whole
answer instantly, runs `nonisolated` so the work happens off the main actor, and is
cancellable at the stream. Swapping in a real LLM later is a one-line change in
`AppEnvironment` precisely because the interface was never shaped around the local engine's
convenience.

## What Was Implemented

**The engine (`Core/AI/`)**
- `AIService` — the protocol, plus an `AICapability` enum covering summarize, extract tasks
  and (Phase 4) ask.
- `Summarizer` — extractive summarization: sentence segmentation, lemma-frequency scoring
  with length damping, top-N selection restored to document order.
- `TaskExtractor` — checkbox lines, marker words, and imperative-mood detection, with
  cleanup and de-duplication.
- `Streamer` — chunking with a per-chunk delay and cancellation via `onTermination`.
- `FakeAIService` — composes the three into the protocol.

**Persistence**
- `NoteSummaryEntity` (one per note) and `GeneratedTaskEntity` (many per note), both
  cascade-deleted from `NoteEntity`.
- `StoreChangeBroadcaster` — one change signal shared by both repositories, so a write in
  one republishes the other.

**Domain**
- `NoteSummary`, `GeneratedTask`, `SummaryLength`.
- `AIRepository` protocol.
- Use cases: `SummarizeNoteUseCase`, `ExtractTasksUseCase`, `ObserveSummaryUseCase`,
  `ObserveTasksUseCase`, `ToggleTaskUseCase`, `DeleteTaskUseCase`, `ClearAIHistoryUseCase`.

**Data**
- `SwiftDataAIRepository` — drives the engine, drains the stream, reconciles and persists.
- `SummaryMapper` / `GeneratedTaskMapper`.

**UI**
- `AIActionBar`, `SummaryPanel` and `TaskRow` in the design system.
- Note Detail gained the action bar, the summary panel and a checkable action-items
  section, with per-action progress, an error alert that doesn't destroy the screen, and
  cancellation when the view goes away.

**Settings** — `SettingsStore.summaryLength` (the picker for it is Phase 5).

**Docs** — `docs/AI_ENGINE.md`, covering the algorithms, the streaming model, and the
real-LLM swap path including why keys never ship in a client.

**Tests** — the suite grows from 69 to **127**.

## iOS / Swift Concepts Demonstrated

**`NaturalLanguage`: `NLTokenizer` and `NLTagger`.** `NLTokenizer(unit: .sentence)` handles
sentence boundaries properly — abbreviations, decimals and quotes all defeat splitting on
`.`. `NLTagger` runs two schemes at once: `.lexicalClass` to keep content words and drop
the articles and pronouns that appear in every sentence, and `.lemma` to fold "ships",
"shipped" and "shipping" into `ship` so they count as the same term.

**Lemma equality as a grammar test.** The nicest trick in the phase. Detecting imperatives
by "first word is a verb" produces false positives — "Meeting ran long" opens with a
verb-ish token. Adding "and the word equals its own lemma" fixes it, because English
imperatives are base-form by definition: `ship → ship` passes, `meeting → meet` and
`shipped → ship` fail.

**`AsyncStream` as a producer, not just a consumer.** Phase 2 consumed streams the
repository produced from writes. Here the stream is a genuine producer with a task behind
it, and `continuation.onTermination = { _ in task.cancel() }` is the entire cancellation
story: consumer stops → stream terminates → producing task cancels → work stops.

**Isolation as a design tool.** `AIService` is `nonisolated` and `Sendable`, taking a
`Sendable` `Note`. That is what lets the NaturalLanguage work run off the main actor while
the `@MainActor` repository handles only the persistence. It also retroactively justifies
Phase 2's decision to keep a plain `Note` struct separate from `NoteEntity` — a `@Model`
class could not have crossed that boundary.

**A shared change broadcaster.** Two repositories over one `ModelContext`, with data linked
by cascade delete, need a shared invalidation signal. `StoreChangeBroadcaster` is
deliberately coarse — any write wakes every listener, each re-reads its own slice — because
for a local library the re-read costs microseconds and precision would buy only bookkeeping.

**Reconciliation instead of replacement.** Re-running Extract Tasks matches on text: items
still present keep their id and `isDone`, items gone are deleted, new items are added, and
every item's `orderIndex` is refreshed to the note's current order. Ticking something off
and re-running does not un-tick it.

**Cascade delete rules.** `@Relationship(deleteRule: .cascade, inverse:)` means deleting a
note removes its summary and tasks with no cleanup code — and, combined with the
broadcaster, the Tasks list notices.

**Stateless services.** `summarize` carries its own `maxPoints` rather than the engine
reading a setting. That keeps `AIService` free of mutable state and therefore trivially
`Sendable`, with `SummarizeNoteUseCase` resolving the preference. Stateless is what makes
the type safe to share across actors.

**Errors that don't take the screen down.** An AI failure sets `aiErrorMessage`, which
drives an alert, while `state` keeps holding the note. Only a note-level failure changes
`state`.

## Data Flow

```
NoteDetailView — tap "Summarize"
   → NoteDetailViewModel.perform(.summarize)      runningAction = .summarize
      → SummarizeNoteUseCase          reads settingsStore.summaryLength → maxPoints
         → AIRepository.summarize(note:maxPoints:)
            → AIService.run(.summarize(maxPoints:), on: note)   ── nonisolated ──▶
                 Summarizer → NLTokenizer / NLTagger → ranked sentences
                 Streamer   → AsyncStream<String> chunks
            ← repository drains the stream, splits on newlines
            → SwiftData: insert or update NoteSummaryEntity
            → broadcaster.storeDidChange()
   → every observeSummary / observeTasks / observeNotes consumer re-emits
   → SummaryPanel re-renders, runningAction = nil
```

The view never touches the engine, and the engine never touches the store.

## Important Files Added

| File | Purpose |
|---|---|
| `NoteMind/Core/AI/AIService.swift` | The engine protocol and `AICapability` |
| `NoteMind/Core/AI/Summarizer.swift` | Extractive summarization over NaturalLanguage |
| `NoteMind/Core/AI/TaskExtractor.swift` | Checkbox / marker / imperative action detection |
| `NoteMind/Core/AI/Streamer.swift` | Chunking, pacing and cancellation |
| `NoteMind/Core/AI/FakeAIService.swift` | The default on-device engine |
| `NoteMind/Core/Persistence/NoteSummaryEntity.swift` | Persisted summary, cascade-deleted |
| `NoteMind/Core/Persistence/GeneratedTaskEntity.swift` | Persisted task with a stable order index |
| `NoteMind/Core/Persistence/StoreChangeBroadcaster.swift` | Cross-repository change signal |
| `NoteMind/Domain/Model/NoteSummary.swift` | Domain summary |
| `NoteMind/Domain/Model/GeneratedTask.swift` | Domain task |
| `NoteMind/Domain/Model/SummaryLength.swift` | Brief / standard / detailed point budgets |
| `NoteMind/Domain/Repository/AIRepository.swift` | Run-and-persist contract |
| `NoteMind/Domain/UseCase/AIUseCases.swift` | Summarize, extract, observe summary |
| `NoteMind/Domain/UseCase/GeneratedTaskUseCases.swift` | Observe / toggle / delete / clear |
| `NoteMind/Data/Mapper/AIMapper.swift` | Entity → domain for summaries and tasks |
| `NoteMind/Data/Repository/SwiftDataAIRepository.swift` | Drives the engine, persists results |
| `NoteMind/Core/DesignSystem/Components/AIActionBar.swift` | Summarize / Extract / Ask row |
| `NoteMind/Core/DesignSystem/Components/SummaryPanel.swift` | Key points with a redo affordance |
| `NoteMind/Core/DesignSystem/Components/TaskRow.swift` | Checkbox row for an action item |
| `NoteMindTests/AI/SummarizerTests.swift` | Ranking, budgets, verbatim extraction |
| `NoteMindTests/AI/TaskExtractorTests.swift` | All three signals plus the negatives |
| `NoteMindTests/AI/StreamerTests.swift` | Chunk fidelity and cancellation |
| `NoteMindTests/Data/AIRepositoryTests.swift` | Persistence, reconciliation, cascade |
| `docs/AI_ENGINE.md` | How the engine works and how to replace it |

Files changed: `NoteEntity` (cascade relationships), `PersistenceController` (schema),
`SwiftDataNoteRepository` (shared broadcaster), `AppEnvironment` (engine + AI use cases),
`SettingsStore` (`summaryLength`), `NoteDetailViewModel` / `NoteDetailView` (assistant),
`TasksView` (copy), and the Phase 2 test support and detail-view-model tests.

## Important Types Added

| Type | Kind | Responsibility | Why it lives there |
|---|---|---|---|
| `AIService` | `protocol, Sendable` | The engine boundary | `Core/AI/` — infrastructure the domain calls through a repository |
| `AICapability` | `enum, Sendable` | Names what the assistant can do | `Core/AI/` — part of the engine contract |
| `Summarizer` | `struct, Sendable` | Rank and select sentences | `Core/AI/` — pure analysis, no storage |
| `TaskExtractor` | `struct, Sendable` | Find action items | `Core/AI/` — pure analysis |
| `Streamer` | `struct, Sendable` | Chunk, pace, cancel | `Core/AI/` — delivery, separate from analysis |
| `FakeAIService` | `struct: AIService` | The default engine | `Core/AI/` — the swappable implementation |
| `StoreChangeBroadcaster` | `@MainActor final class` | One change signal | `Core/Persistence/` — infrastructure shared by repositories |
| `NoteSummary` / `GeneratedTask` | `struct, Sendable` | Domain AI output | `Domain/Model/` — crosses actors, so a value type |
| `SummaryLength` | `enum, Sendable` | Point budget preference | `Domain/Model/` — a user-facing concept |
| `AIRepository` | `@MainActor protocol` | Run and persist | `Domain/Repository/` — the domain states its need |
| `SwiftDataAIRepository` | `@MainActor final class` | Drain, reconcile, store | `Data/Repository/` — the concrete side |
| `AIActionBar.Action` | `enum, Hashable` | Which assistant action | With its component; the view model reuses it as its running-action type |

## Folder Structure Changes

New: `NoteMind/Core/AI/` and `NoteMindTests/AI/`. Everything else slotted into folders that
already existed — which is the payoff from Phases 1 and 2.

Still to come: `Feature/AskNote/` (Phase 4).

## Interview Notes

**Is this actually AI?**
No, and the app says so in Settings and in the docs. It is classical NLP: term-frequency
sentence ranking (Luhn's method, essentially) plus rule-based action detection, with Apple's
`NaturalLanguage` supplying tokenisation, POS tagging and lemmatisation. What it *is* built
like is a real AI feature — streaming, cancellable, behind a protocol — so the interesting
engineering is unaffected by the engine being local.

**Why extractive summarization rather than abstractive?**
Extractive selects existing sentences; abstractive writes new ones. Selection cannot
hallucinate, which is the right default for someone's own notes, and a test enforces it:
every returned point must appear verbatim in the source. An abstractive summary needs a
language model, and that needs a backend.

**Why divide the sentence score by √length?**
Longer sentences contain more terms, so an undamped sum returns the longest sentences every
time. Long sentences do carry more information, just not proportionally more — the square
root is the standard damping for exactly this.

**How do you tell an imperative from a description without a parser?**
Tag the first word. If it's a verb *and* the word equals its own lemma, it's base form, and
English imperatives are base-form. "Ship" passes; "Shipped" (lemma "ship") and "Meeting"
(lemma "meet") fail. One extra condition, most false positives gone.

**Why stream a result you already have?**
Because the interface is the product of this decision, not the implementation. Writing the
UI, the repository and the tests against `AsyncStream<String>` means a real streaming model
drops in without touching any of them. Building the fast path first and retrofitting
streaming later would mean rewriting every consumer.

**How does cancellation actually work?**
`AsyncStream`'s `onTermination` fires when the consumer stops — task cancelled, view gone,
or Stop tapped. It cancels the producing task, whose loop checks `Task.isCancelled` between
chunks and whose `Task.sleep` throws when cancelled. Nothing runs behind a screen the user
has left. The same mechanism powers Phase 4's Stop button.

**Why is `AIService` `nonisolated` when everything else is `@MainActor`?**
So the analysis runs off the main actor. It takes a `Sendable` `Note` and returns a
`Sendable` stream, so nothing needs to hop. This is the concrete payoff of keeping the
domain model a value type instead of passing `@Model` objects around.

**Why did you need a `StoreChangeBroadcaster`?**
Two repositories share one `ModelContext`, and deleting a note cascades to its summary and
tasks. Without a shared signal, a delete through `NoteRepository` would leave `AIRepository`
publishing rows that had already been removed. Each repository listens, re-reads its own
slice, and republishes.

**Re-running Extract Tasks — why not just delete and re-insert?**
Because `isDone` is the user's data, not the engine's. Wiping it on every run would make the
feature hostile. The repository reconciles on text: survivors keep their id and state, stale
items go, new ones arrive, and positions are refreshed.

**Why does `AICapability.summarize` carry `maxPoints` instead of the engine reading the
setting?**
Statelessness. An engine with no mutable configuration is trivially `Sendable` and trivially
testable. Resolving the preference is the use case's job.

## Learning Checklist

- ✅ `NLTokenizer` for sentence segmentation
- ✅ `NLTagger` with `.lexicalClass` and `.lemma` schemes together
- ✅ Lemmatisation for term normalisation, and lemma equality as a base-form test
- ✅ Term-frequency sentence scoring with length damping
- ✅ `AsyncStream` with a producing task and `onTermination` cancellation
- ✅ `nonisolated` + `Sendable` services running work off the main actor
- ✅ SwiftData cascade delete rules
- ✅ A shared invalidation signal across repositories
- ✅ Reconciling generated data against user-owned state
- ✅ Stable ordering for rows created in the same instant
- ✅ Feature-level errors that don't replace the screen's primary state
- □ Grounded question answering with retrieval *(Phase 4)*
- □ Token-by-token UI with a working Stop button *(Phase 4)*

## Future Improvements

- **The summarizer has no idea what a note is for.** Term frequency picks the sentence that
  reuses the note's vocabulary, which is often but not always the important one. Sentence
  position weighting (first and last sentences of a paragraph) is a cheap improvement;
  TextRank is the next step up.
- **Task detection is English-only.** The lemma trick relies on English imperatives being
  base-form. `NLLanguageRecognizer` could at least detect when the note is in another
  language and skip signal 3 rather than guess.
- **The artificial delay is a demo affordance.** Phase 5 wires it to the streaming-speed
  setting; a real engine would drop it entirely.
- **Summaries and tasks can go stale.** Editing a note doesn't invalidate the summary
  generated from the old text. A "generated before your last edit" marker would be honest;
  auto-re-running would be presumptuous.
- **No summary history.** Re-running replaces. Keeping the previous summary would let a user
  compare, at the cost of a list where there is now one row.
- **`SummaryLength` has no UI yet** — the store property is read on every run, but the
  picker lands in Phase 5 with the rest of Settings.
