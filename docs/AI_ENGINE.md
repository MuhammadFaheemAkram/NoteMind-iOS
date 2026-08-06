# The NoteMind AI Engine

NoteMind's assistant runs **entirely on the device**. There is no network call anywhere in
the app, no account, and no API key. This document explains what the assistant actually
does, why it is built the way it is, and exactly how a real LLM would take its place.

> **The honest summary.** This is not a language model. It is a rule-based and statistical
> text analyser built on Apple's first-party **NaturalLanguage** framework. It can rank a
> note's sentences and spot its action items. It cannot reason, paraphrase, or answer
> anything the note does not already contain — and it is designed so that it *can't*
> pretend otherwise.

---

## Why simulate instead of integrating?

Three reasons, in order of importance:

1. **An API key cannot ship in a client.** Anything embedded in an app bundle is readable
   by anyone who downloads it — obfuscation only changes how long it takes. A real
   integration needs a backend that holds the key, which is a different project.
2. **The interesting engineering is on this side of the boundary.** Streaming, cancellation,
   state modelling, persistence and testability are the same whether the tokens come from a
   model or a local function — and they are what the app is demonstrating.
3. **It works offline, costs nothing, and is deterministic**, which makes it testable in a
   way a live model is not.

---

## Architecture

```
Feature layer            NoteDetailViewModel
                                │  intents: summarize / extractTasks / ask
                                ▼
Domain layer             SummarizeNoteUseCase · ExtractTasksUseCase
                                │
                                ▼
                         AIRepository  (protocol)
                                │
Data layer               SwiftDataAIRepository ──── persists ───▶ SwiftData
                                │
                                │ AIService.run(capability, on: note)
                                ▼
Core/AI                  AIService  (protocol)
                                │
                         FakeAIService
                            ├── Summarizer      (NaturalLanguage)
                            ├── TaskExtractor   (NaturalLanguage + rules)
                            └── Streamer        (chunking + delay)
```

Two boundaries matter:

- **`AIService`** is the *engine* boundary. It is stateless, `Sendable`, `nonisolated`, and
  knows nothing about storage. Swapping the engine means conforming a new type to it.
- **`AIRepository`** is the *persistence* boundary. It drives the engine, drains the
  stream, and stores the results. Nothing above it knows a stream was involved.

Because `AIService` is `nonisolated` and takes a `Sendable` `Note` value, the analysis runs
off the main actor. Only the finished text comes back to be written. That is the practical
reason `Note` is a `struct` and not the SwiftData `@Model` class.

---

## The interface

```swift
enum AICapability: Sendable, Equatable {
    case summarize(maxPoints: Int)
    case extractTasks
    case ask(question: String)
}

protocol AIService: Sendable {
    func run(_ capability: AICapability, on note: Note) -> AsyncStream<String>
}
```

Every capability returns `AsyncStream<String>`, even the ones whose result is known
instantly. That is deliberate: it is the shape a real streaming model has, so the UI, the
repository and the tests are already written against the interface they would keep.

`summarize` carries its own point budget rather than reading a setting. That keeps the
engine stateless — and therefore trivially `Sendable` — with `SummarizeNoteUseCase`
resolving the user's preference and passing it in.

Line-oriented capabilities (`summarize`, `extractTasks`) emit their items separated by
newlines; the repository splits them back out. `ask` returns prose.

---

## Summarize — extractive summarization

**What it does:** returns 3–6 of the note's own sentences, the ones carrying the most of
its vocabulary, in the order they appear.

**Why extractive:** an extractive summarizer selects; an abstractive one writes. Selection
has a property worth having in a notes app — it is structurally incapable of inventing a
fact. A test asserts exactly this: every returned point must appear verbatim in the source.

**The algorithm** (`Core/AI/Summarizer.swift`):

1. **Segment** the note into sentences with `NLTokenizer(unit: .sentence)`. Sentence
   boundaries are harder than splitting on `.` — abbreviations, decimals and quotes all
   break the naive version. This is the first thing NaturalLanguage buys.
2. **Short-circuit.** If there are no more sentences than the budget allows, the note *is*
   its own summary; return it.
3. **Count vocabulary.** Walk the note with `NLTagger` using two schemes at once:
   - `.lexicalClass` to keep only content words (nouns, verbs, adjectives, unknown words)
     and drop the articles, prepositions and pronouns that appear in every sentence and so
     distinguish none of them.
   - `.lemma` to normalise inflections, so "ships", "shipped" and "shipping" all count
     toward `ship`. This is the second thing NaturalLanguage buys, and it materially
     improves ranking on real notes.
4. **Score each sentence** as the sum of its content lemmas' document frequencies, divided
   by `√(number of content words)`. Long sentences genuinely carry more information, but
   not proportionally more — undamped totals would simply return the longest sentences
   every time.
5. **Take the top N**, then **re-sort into document order** so the summary reads like the
   note rather than a ranked list.

**Limitations, stated plainly.** It cannot compress two sentences into one. It has no
notion of what the note is *for*. A note whose most important sentence is short and uses
rare words will rank that sentence low. This is a classic technique from the 1950s
(Luhn's method, in essence), and it behaves like one.

---

## Extract Tasks — action-item detection

**What it does:** returns the note's action items as short, cleaned-up strings.

**The three signals** (`Core/AI/TaskExtractor.swift`), strongest first:

1. **Checkbox lines** — `- [ ] Buy milk`. Unambiguous, so no further test is applied.
   `- [x]` items are skipped: the writer has already marked them done.
2. **Marker words** — a line beginning `TODO:`, `FIXME:`, `Action item:`, or an opener like
   "need to", "remember to", "make sure to", "don't forget to".
3. **Imperative mood** — a sentence whose first word is a base-form verb.

Signal 3 is the one that needs care, and it is where the framework earns its place. Tagging
the first word as a verb is *not* sufficient: "Meeting ran long" also opens with something a
tagger may label a verb. The extra condition is that **the word must equal its own lemma**:

| Sentence | First word | Lemma | Base form? | Task? |
|---|---|---|---|---|
| Ship the editor this week. | ship | ship | ✅ | ✅ |
| Write the migration note. | write | write | ✅ | ✅ |
| Meeting ran long today. | meeting | meet | ❌ | ❌ |
| Shipped the editor yesterday. | shipped | ship | ❌ | ❌ |
| We agreed to ship the editor. | we | *(pronoun)* | — | ❌ |

English imperatives are base-form by definition, so this single check removes most false
positives at no cost.

**Also applied:** questions are never tasks; a bare verb with no object ("Ship.") is
ignored; plain bullets (`-`, `*`, `•`) still have to look actionable, because a bullet is a
formatting choice rather than a promise of action; results are de-duplicated
case-insensitively and capped at 25.

**Cleanup:** marker words and list punctuation are stripped, trailing `.`/`,`/`;` removed,
and the first letter capitalised, so `- [ ] send the agenda.` becomes `Send the agenda`.

**Reconciliation.** Re-running Extract Tasks does not wipe the list. The repository matches
on task text: items still present keep their identity and their `isDone` state, items no
longer in the note are removed, new items are added. Ticking something off and re-running
does not un-tick it.

---

## Ask — grounded question answering

Arriving in **Phase 4** (`NoteQA`). The design: retrieve the note's most relevant sentences
by keyword overlap with the question, and compose an answer from them. When nothing matches
well enough, it says so rather than guessing — the same anti-fabrication stance as
Summarize, enforced by the fact that it can only return text the note contains.

---

## Streaming and cancellation

`Streamer` splits the finished text into small groups of words and yields them with a short
pause between each.

```swift
AsyncStream { continuation in
    let task = Task {
        for chunk in chunks {
            guard !Task.isCancelled else { break }
            continuation.yield(chunk)
            try? await Task.sleep(for: chunkDelay)
        }
        continuation.finish()
    }
    continuation.onTermination = { _ in task.cancel() }
}
```

The `onTermination` line is the whole cancellation story. When a consumer stops — the task
is cancelled, the view disappears, or Phase 4's Stop button is tapped — the stream
terminates, which cancels the producing task, which stops the work. Nothing keeps running
behind a screen the user has left.

Chunking preserves the input exactly: concatenating every chunk reproduces the original
string, newlines included. That is asserted by a test, and it is what allows the repository
to reassemble line-oriented output reliably.

The artificial delay is honest about what it is: the on-device engine knows its whole
answer immediately. The delay exists so the interface is the one a real model would need.

---

## Persistence

| Domain type | `@Model` | Notes |
|---|---|---|
| `NoteSummary` | `NoteSummaryEntity` | One per note; re-running replaces it |
| `GeneratedTask` | `GeneratedTaskEntity` | Many per note; `isDone` is user-owned |

Both relate to `NoteEntity` with `deleteRule: .cascade`, so deleting a note takes its AI
output with it. Because two repositories now write to the same `ModelContext` and their
data is linked by that cascade, they share a `StoreChangeBroadcaster`: any write wakes every
repository, each re-reads its own slice and republishes. Without it, deleting a note through
`NoteRepository` would leave `AIRepository` publishing rows that no longer exist.

---

## Swapping in a real LLM

The engine boundary is one protocol with one method, so the work is contained.

### 1. Write a new `AIService`

```swift
struct RemoteAIService: AIService {
    let client: LLMClient          // your backend, not a model vendor

    func run(_ capability: AICapability, on note: Note) -> AsyncStream<String> {
        AsyncStream { continuation in
            let task = Task {
                do {
                    for try await token in client.stream(prompt: prompt(for: capability, note: note)) {
                        continuation.yield(token)
                    }
                } catch {
                    // Surface as a terminal state your repository can distinguish.
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }   // still the whole story
        }
    }
}
```

### 2. Change one line

```swift
// AppEnvironment.init
aiService: any AIService = FakeAIService()   // → RemoteAIService(client: …)
```

No view, view model, use case or repository changes. That is the entire point of the
boundary.

### 3. Decide how structure comes back

`summarize` and `extractTasks` are line-oriented today. With a real model you have two
options: keep the line contract and instruct the model to emit one item per line, or move
to structured output (JSON / tool calls) and give `AIService` a second, non-streaming
method for the structured capabilities. The second is more robust; the first requires no
interface change.

### 4. Handle what a local engine never had

- **Failure.** Networks time out and models refuse. `AppError.ai` already exists and the UI
  already renders it, but the repository would need to distinguish an empty result from a
  failed one.
- **Latency.** The artificial delay comes out; real latency goes in. The loading states are
  already there.
- **Cost and rate limits.** Debounce or explicitly gate the AI actions.
- **Privacy.** The note text leaves the device. That is a user-facing change and belongs in
  the UI, not just the changelog.

### 5. Never ship the key

The client must talk to **your** backend, and the backend holds the provider credential.
Concretely:

- No API key in `Info.plist`, in source, in an `.xcconfig`, or in the asset catalogue. All
  of it ships inside the `.ipa` and all of it is extractable.
- Obfuscation is not a mitigation. It raises the effort from seconds to minutes.
- A leaked key is billed to you and revoked by you — and revoking it breaks every installed
  copy of the app until users update.
- The backend is also where rate limiting, abuse controls, prompt versioning and audit
  logging belong. None of those can live in a client you do not control.

If you need per-user limits without a full backend, a thin proxy — authenticate the user,
attach the provider key server-side, forward the stream — is the minimum viable version.

---

## Testing the engine

Because everything is deterministic and pure, the engine tests need no store, no actor and
no network:

- **Summarizer** — non-empty points for a paragraph; the count never exceeds the budget;
  every point appears verbatim in the source; document order is preserved; salient
  sentences beat off-topic ones; blank input yields nothing.
- **TaskExtractor** — checkbox, marker and imperative signals each fire; checked items,
  questions, prose and inflected openers are all ignored; duplicates collapse; text is
  normalised.
- **Streamer** — chunks concatenate back to the input exactly at every chunk size;
  newlines survive; cancellation stops emission early.
- **AIRepository** — summaries persist and replace; extraction preserves `isDone` across
  re-runs and drops stale items; deleting a note cascades and republishes.
