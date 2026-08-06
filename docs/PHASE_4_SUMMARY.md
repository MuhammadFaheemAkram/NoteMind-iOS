# Phase 4 — Streaming Ask-Your-Notes

## Phase Goal

Phase 3 built an assistant that answers when you press a button. This phase makes it
*converse*: ask a note a question, watch the answer type itself in, and stop it mid-sentence
if you've seen enough.

Two things are genuinely new here.

The first is **grounded retrieval**. Summarize ranks a note's sentences by how central they
are; Ask ranks them by how well they answer *this* question. That means reducing the
question to its meaningful words, weighting them by how diagnostic each one is, and — the
part that matters most — saying "I couldn't find that" rather than producing something
plausible. The engine cannot fabricate, because the only text it can emit is text the note
already contains.

The second is **cancellation that actually cancels**. A Stop button that merely hides output
is a lie. Here, stopping cancels the consuming task, which terminates the `AsyncStream`,
which cancels the producing task through `onTermination`. The work stops. And what had
already arrived is kept — both on screen and in the persisted transcript — because that is
what the user actually saw.

## What Was Implemented

**The QA engine (`Core/AI/NoteQA.swift`)**
- Question → content terms, minus auxiliaries and meta-verbs.
- Sentences scored by IDF-weighted term overlap, computed over the note's own sentences.
- Top matches returned in document order; a fallback message when nothing matches.
- `isFallback(_:)` so the UI can tell the engine's own words from the note's.

**Per-call delivery options**
- `AIRunOptions` carries `chunkDelay`. Capability parameters describe the answer; options
  describe the transport. Summarize and Extract Tasks now run at `.zero` because their
  results are drained in one go; only Ask is paced.
- `StreamingSpeed` (slow / natural / fast / instant) in `SettingsStore`, read by
  `AskNoteUseCase`. Its picker lands in Phase 5.

**Chat persistence**
- `ChatMessage` domain model with a `user`/`assistant` role.
- `ChatTurnEntity`, cascade-deleted with its note, with a stable `orderIndex`.
- `AIRepository.ask(note:question:chunkDelay:)` streams the answer while persisting the
  question up front and the answer (partial or complete) at the end;
  `chatHistory(noteID:)` and `clearChat(noteID:)` alongside.
- `clearAIHistory()` now clears conversations too.

**UI**
- `StreamingBubble` — both roles, a blinking caret while streaming, and a "grounded in this
  note" attribution shown only when the text really came from the note.
- `AskNoteView` — a sheet with the transcript, auto-scroll, an empty state with example
  questions, and an input bar whose Send becomes Stop while streaming.
- `AskNoteViewModel` — history, streaming state, cancellation, clearing.
- Note Detail enables Ask and presents the sheet through the router; all three actions are
  disabled for a note with no body.

**Tests** — the suite grows from 127 to **165**.

## iOS / Swift Concepts Demonstrated

**IDF weighting over a document's own sentences.** Classic information retrieval, at note
scale: `log(1 + sentences / (1 + sentencesContaining(term)))`. A word in every sentence
can't discriminate between them; a word in one is highly diagnostic. Scoring by the sum of
matched terms' weights naturally prefers sentences that cover more of the question.

**Matching on lemma *and* surface form.** The lesson of the phase, and it came from a
failing test. Lemma-only matching missed "What is marketing doing?" against "Marketing will
publish a blog post", because the same word lemmatises differently depending on how it's
parsed — noun `marketing` in the note, verb `market` in the question. Indexing both forms
costs nothing: inflections still match through the lemma, part-of-speech disagreements match
through the surface form.

**Cooperative cancellation, end to end.** Swift tasks aren't killed; they're asked to stop
and the code after the suspension point still runs. That is exactly what makes "keep the
partial answer" fall out for free: `for await` exits, and the statements after it commit
whatever arrived. The chain is `stop()` → `task.cancel()` → stream terminates →
`onTermination` → producer cancels → `Task.sleep` throws → loop exits.

**Deliberately *not* observing.** Everywhere else in the app the UI observes an
`AsyncStream` from the repository. The chat transcript doesn't, and the reason is a real
bug avoided: the in-flight answer lives in `streamingText` until it completes, so a reactive
transcript would clear the draft and receive the persisted turn as two separate updates —
one frame with neither. Appending locally makes it one atomic update. Worth stating because
"always observe" is the kind of rule that quietly produces flicker.

**Options versus parameters.** Splitting `AIRunOptions` out of `AICapability` keeps a
meaningful distinction: what the answer *is* versus how it's *delivered*. A networked
implementation would honour cancellation identically and ignore `chunkDelay` entirely,
because a real model's pacing comes from the network.

**Honesty as a UI concern.** `NoteQA.isFallback` exists because the first version showed
"Grounded in this note" under the *not-found* message — attribution for a sentence the note
never contained. The engine exposes the distinction; the view model interprets it; the
bubble renders it. Small, but it's the difference between a claim that's true and one that
isn't.

**Text concatenation in SwiftUI.** `Text(text) + Text(" ▌")` composes into a single `Text`,
so the caret sits at the end of the last line rather than wrapping onto its own.

## Data Flow

```
AskNoteView — user types a question, taps Send
   → AskNoteViewModel.ask(question)
        appends the user turn locally, isStreaming = true
      → AskNoteUseCase            reads settingsStore.streamingSpeed → chunkDelay
         → AIRepository.ask(note:question:chunkDelay:)
              persists the user turn
            → AIService.run(.ask(question:), on: note, options:)  ── nonisolated ──▶
                 NoteQA  → query terms → IDF weights → best sentences
                 Streamer → AsyncStream<String> chunks, paced
            ← each chunk forwarded to the caller and accumulated
              persists the assistant turn (partial if stopped)
   ← view model appends each chunk to streamingText → bubble grows
   ← on completion: draft cleared and turn appended in one step

Stop:  viewModel.stop() → task.cancel() → stream terminates
       → onTermination → producer cancels → whatever arrived is committed
```

## Important Files Added

| File | Purpose |
|---|---|
| `NoteMind/Core/AI/NoteQA.swift` | Retrieval-based grounded question answering |
| `NoteMind/Core/Persistence/ChatTurnEntity.swift` | Persisted chat turn, cascade-deleted |
| `NoteMind/Domain/Model/ChatMessage.swift` | Domain chat turn with its role |
| `NoteMind/Domain/Model/StreamingSpeed.swift` | Typing-pace preference |
| `NoteMind/Domain/UseCase/ChatUseCases.swift` | Ask, load history, clear conversation |
| `NoteMind/Core/DesignSystem/Components/StreamingBubble.swift` | Chat bubble with caret and attribution |
| `NoteMind/Feature/AskNote/AskNoteViewModel.swift` | Transcript, streaming, cancellation |
| `NoteMind/Feature/AskNote/AskNoteView.swift` | The Ask sheet |
| `NoteMindTests/AI/NoteQATests.swift` | Grounding, ranking, fallbacks, linguistics |
| `NoteMindTests/Data/ChatRepositoryTests.swift` | Streaming, persistence, partial answers |
| `NoteMindTests/Feature/AskNoteViewModelTests.swift` | Transcript state, Stop, clearing |

Files changed: `AIService` (`AIRunOptions`, new signature), `FakeAIService` (NoteQA, pacing
per call), `Summarizer` (`contentTerms`, shared with NoteQA), `AIRepository` +
`SwiftDataAIRepository` (ask, history, clear), `NoteEntity` / `PersistenceController`
(chat schema), `AIMapper` (`ChatMessageMapper`), `SettingsStore` (`streamingSpeed`),
`AppEnvironment` (chat use cases), `NoteDetailView` / `NoteDetailViewModel` (Ask sheet),
`docs/AI_ENGINE.md` (completed).

## Important Types Added

| Type | Kind | Responsibility | Why it lives there |
|---|---|---|---|
| `NoteQA` | `struct, Sendable` | Answer from the note's sentences | `Core/AI/` — pure analysis, no storage |
| `AIRunOptions` | `struct, Sendable` | How output is delivered | `Core/AI/` — part of the engine contract |
| `ChatMessage` | `struct, Sendable` | A conversation turn | `Domain/Model/` — crosses layers as a value |
| `ChatMessage.Role` | `enum: String` | user / assistant | Nested — it has no meaning apart from a message |
| `StreamingSpeed` | `enum, Sendable` | Typing pace preference | `Domain/Model/` — a user-facing concept |
| `ChatTurnEntity` | `@Model final class` | Persisted turn | `Core/Persistence/` — never leaves the data layer |
| `AskNoteUseCase` | `@MainActor struct` | Ask, returning the stream | `Domain/UseCase/` — resolves the pace preference |
| `StreamingBubble` | `struct: View` | Renders a turn | `Core/DesignSystem/Components/` |
| `AskNoteViewModel` | `@MainActor @Observable` | Transcript and streaming state | `Feature/AskNote/` |

## Folder Structure Changes

New: `NoteMind/Feature/AskNote/`. That completes the folder structure the project set out
with in Phase 1 — every planned directory now exists and holds real code.

## Interview Notes

**How does the Stop button actually stop anything?**
Cancellation is cooperative and propagates down the chain: cancelling the view model's task
makes its `for await` return `nil`, which terminates the `AsyncStream`, which fires
`onTermination`, which cancels the producing task, whose `Task.sleep` throws and whose loop
checks `Task.isCancelled`. No polling, no flags. And because Swift doesn't kill tasks, the
statements after the loop still run — which is how the partial answer gets committed
without any special-casing.

**Why keep the partial answer instead of discarding it?**
Because the user saw it. A transcript that silently drops what was on screen is confusing,
and the question is already persisted, so discarding the answer would leave a dangling
question. The repository writes whatever streamed.

**Why doesn't the chat transcript observe the store like everything else?**
Because the in-flight answer isn't in the store yet. If the transcript were reactive,
finishing an answer would be two updates — clear the draft, then receive the persisted turn
— with a frame in between showing neither, which reads as a flicker. Appending locally makes
it one update. It's safe here specifically because nothing else in the app writes chat
turns; if a second writer existed, observing would be the right call and the flicker would
need solving another way.

**How do you stop a retrieval engine from making things up?**
By making it structurally unable to. It selects sentences; it never composes new ones. The
only strings it can emit that aren't from the note are two fixed fallback messages, and
`isFallback` exists so the UI doesn't attribute those to the note either. A test asserts the
property: every answer must be exactly some of the note's own sentences, joined.

**What's IDF doing here, and why compute it over one note?**
Inverse document frequency measures how diagnostic a term is. Over a corpus you'd compute it
across documents; here the "documents" are the note's own sentences, which is the right
granularity because the task is choosing between *those* sentences. A word appearing in all
of them contributes nothing to the choice.

**Why match on both lemma and surface form?**
A word's lemma depends on its parsed part of speech, and the same word can parse differently
in a question than in a note — "marketing" as a noun lemmatises to "marketing", as a verb to
"market". Lemma-only matching misses that pair entirely. Indexing both forms keeps
inflection-folding while removing the part-of-speech mismatch.

**Why is pacing an option rather than a property of the engine?**
Because it's per-call, and because a stateless engine is trivially `Sendable`. It also let
the right thing happen by accident: Summarize and Extract Tasks are drained immediately, so
they now run at zero delay instead of being artificially slowed for output nobody watches.

**How is this testable if the answer streams?**
Every wait in the suite is bounded (`waitUntil`), so a stalled stream fails an assertion
rather than hanging. Cancellation is tested by `break`ing out of the `for await` — which is
exactly what the UI does — and asserting both that fewer chunks arrived and that the partial
answer was persisted.

## Learning Checklist

- ✅ Retrieval-based question answering with IDF term weighting
- ✅ Lemma + surface-form indexing, and why lemma alone isn't enough
- ✅ Cooperative cancellation through `AsyncStream.onTermination`
- ✅ Committing partial work after cancellation
- ✅ Per-call options versus stored configuration on a `Sendable` service
- ✅ When *not* to observe: local append versus reactive transcript
- ✅ `Text` concatenation for an inline streaming caret
- ✅ Sheet presentation through a type-safe `SheetRoute` and `@Bindable` router
- ✅ `ScrollViewReader` auto-scroll driven by streaming state
- ✅ Attribution honesty — distinguishing engine output from source text
- □ Library-wide task list, tag management, settings UI *(Phase 5)*
- □ CI and the full open-source file set *(Phase 6)*

## Future Improvements

- **Retrieval is sentence-level and single-note.** It can't answer a question whose answer
  spans two sentences, and it never looks at other notes. Sentence-window retrieval would
  fix the first; a library-wide index would be a different feature.
- **The note's title isn't searched.** Only the body is, so "what is this note about?" can
  miss the most obvious answer. Including the title as a retrievable sentence is a small
  change with a slightly odd failure mode (answers that are just the title), which is why
  it's deferred rather than done.
- **No synonym or embedding matching.** "Who's responsible for the migration?" won't match
  "Priya owns the migration note" unless a term overlaps. On-device embeddings via
  `NLEmbedding` would be the natural upgrade and stay entirely local.
- **The transcript has no in-place editing or retry.** Re-asking means retyping.
- **Summaries and conversations can outlive the text they came from.** Editing a note
  doesn't mark its answers stale. A "generated before your last edit" marker would be
  honest; silently re-running would not.
- **`StreamingSpeed` has no UI yet** — the value is read on every question, but the picker
  arrives in Phase 5 with the rest of Settings.
