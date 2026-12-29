# The NoteMind AI Engine

NoteMind has two engines behind one protocol: one **on the device**, and the **real AI**, a
language model behind the NoteMind server. The first part of this document is about the engine
on the device, the second about [the real AI](#the-real-ai) and who answers when.

> **The honest summary.** The engine on the device is not a language model. It is a rule-based and statistical
> text analyser built on Apple's first-party **NaturalLanguage** framework. It can rank a
> note's sentences and spot its action items. It cannot reason, paraphrase, or answer
> anything the note does not already contain — and it is designed so that it *can't*
> pretend otherwise.

---

## Why an engine on the device?

It came first, and it stayed as the default and as the fallback. The reasons, in order of
importance:

1. **An API key cannot ship in a client.** Anything embedded in an app bundle is readable
   by anyone who downloads it — obfuscation only changes how long it takes. The real
   AI needs a backend that holds the key, and that is its own project now.
2. **The interesting engineering is on this side of the boundary.** Streaming, cancellation,
   state modelling, persistence and testability are the same whether the tokens come from a
   model or a local function — and they are what the app is demonstrating.
3. **It works offline, costs nothing, and is deterministic**, which makes it testable in a
   way a live model is not.

---

## Architecture

```
Feature layer            NoteDetailViewModel · AskNoteViewModel
                                │  intents: summarize / extractTasks / ask
                                ▼
Domain layer             SummarizeNoteUseCase · ExtractTasksUseCase · AskNoteUseCase
                                │
                                ▼
                         AIRepository  (protocol)
                                │
Data layer               SwiftDataAIRepository ──── persists ───▶ SwiftData
                                │
                                │ AIService.run(capability, on: note, options:)
                                ▼
Core/AI                  AIService  (protocol)
                                │
                         FakeAIService
                            ├── Summarizer      (NaturalLanguage)
                            ├── TaskExtractor   (NaturalLanguage + rules)
                            ├── NoteQA          (retrieval over the note)
                            └── Streamer        (chunking + pacing)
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

struct AIRunOptions: Sendable, Equatable {
    var chunkDelay: Duration = .zero
    var engine: AIEngine = .onDevice
}

struct AIPiece: Sendable, Equatable {
    let text: String
    let source: AnswerSource     // who gave it, and why the device answered if it did
}

typealias AIStream = AsyncThrowingStream<AIPiece, any Error>

protocol AIService: Sendable {
    func run(_ capability: AICapability, on note: Note, options: AIRunOptions) -> AIStream
}
```

Every capability returns a stream, even the ones whose result is known instantly, because that
is the shape a real model has. The stream can fail: a network breaks in the middle, and half an
answer must never look like a whole one.

The split between capability and options is deliberate too: **capability parameters
describe the answer, options describe the transport.** `summarize` carries its own point
budget; pacing is an option. Both are passed per call rather than stored, which is what
keeps the engine stateless — and therefore trivially `Sendable`. The use cases resolve the
user's preferences and pass them in.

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
old and new tasks (see [The same task again](#the-same-task-again)): items still present keep their identity and their `isDone` state, items no
longer in the note are removed, new items are added. Ticking something off and re-running
does not un-tick it.

---

## Ask — grounded question answering

**What it does:** answers a question using the note's own sentences, and says so plainly
when the note doesn't contain the answer.

**The algorithm** (`Core/AI/NoteQA.swift`):

1. **Reduce the question to query terms** — its content words, minus a small list of
   auxiliaries ("is", "does", "have") and meta-verbs ("say", "tell", "mention") that survive
   part-of-speech filtering but carry no topic meaning.
2. **Index every sentence** by its content words.
3. **Weight each query term by IDF** over the note's own sentences:
   `log(1 + sentences / (1 + sentencesContaining(term)))`. A word appearing in every
   sentence can't tell you which sentence to pick; a word appearing once is highly
   diagnostic.
4. **Score each sentence** as the sum of the IDF weights of the query terms it contains.
5. **Return the best few**, restored to document order. If nothing scores above zero,
   return the not-found message.

**Matching on lemma *and* surface form.** The first version matched lemmas only, and missed
an obvious case: "Marketing will publish a blog post" parses "Marketing" as a noun (lemma
`marketing`), while "What is marketing doing?" parses it as a verb (lemma `market`). Same
word, different lemma, no match. Indexing both the lemma and the lowercased surface form
costs nothing and removes the whole class of failure — inflections still match through the
lemma, and part-of-speech disagreements still match through the surface form.

**It cannot fabricate.** The only text it can emit is text the note contains, plus two fixed
fallback messages. A test asserts the property directly: every answer must be exactly some
of the note's own sentences, joined. The UI holds up its end too — `NoteQA.isFallback`
tells the chat bubble to withhold the "grounded in this note" attribution from the engine's
own messages, so the app never claims to be quoting something it isn't.

**Conversations persist.** Each turn is a `ChatTurnEntity` cascade-deleted with its note.
The question is written before the first chunk streams, so a stopped answer still leaves a
coherent transcript — and whatever text arrived before the Stop is recorded as the
assistant's turn, because that is what the user actually saw. When the answer *breaks*, the
question is taken out again: the screen keeps both and offers another try.

---

## Streaming and cancellation

`Streamer` splits the finished text into small groups of words and yields them with a short
pause between each.

```swift
AsyncThrowingStream { continuation in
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
answer immediately. The delay exists so the interface is the one a real model would need —
and it is scoped to where it helps. Pacing is passed per call through `AIRunOptions`, so
Summarize and Extract Tasks, whose results the repository drains in one go, run at
`.zero`; only Ask, whose output the user watches arrive, uses the pace from the
streaming-speed setting. Slowing down a result nobody is watching would be latency
theatre.

---

## Persistence

| Domain type | `@Model` | Notes |
|---|---|---|
| `NoteSummary` | `NoteSummaryEntity` | One per note; re-running replaces it |
| `GeneratedTask` | `GeneratedTaskEntity` | Many per note; `isDone` is user-owned |
| `ChatMessage` | `ChatTurnEntity` | Many per note; role stored as its raw string |

Both relate to `NoteEntity` with `deleteRule: .cascade`, so deleting a note takes its AI
output with it. Because two repositories now write to the same `ModelContext` and their
data is linked by that cascade, they share a `StoreChangeBroadcaster`: any write wakes every
repository, each re-reads its own slice and republishes. Without it, deleting a note through
`NoteRepository` would leave `AIRepository` publishing rows that no longer exist.

---

## The real AI

`RemoteAIService` is the second `AIService`. It sends the text of the note to the NoteMind
server and reads the answer as server-sent events:

```
data: {"delta": "Launch 24 March"}
data: {"delta": " ko hoga."}
data: {"done": true}
```

A summary keeps the line contract: one point per line. Tasks have a request of their own,
`ai/tasks`, that answers at once and not as a stream. Each task has a title, the exact quote from
the note, and if there is one the wording of the date and the day:

```
{"title": "API ready karni hai", "quote": "Friday tak API ready karni hai",
 "due_text": "Friday tak", "due_date": "2027-03-05"}
```

The app sends the day the note was *written*, on this device's calendar, because "Friday" counts
from there and not from today.

### Reading the stream

- **Only `done` is a good end.** A stream that just stops is an error, however good the text
  before it looks.
- **Own line reader.** `URLSession.AsyncBytes.lines` also splits at U+2028 and U+0085, which may
  stand inside an answer. `EventLineReader` splits at the byte `\n` only, so a letter that the
  network cuts in half is no problem either.
- **15 seconds to start, then 60 seconds of silence.** A server that doesn't start to answer
  counts as no connection.
- **Stop closes the connection**, and then the server stops the model. It is the same
  `onTermination` chain as above.
- **Limits.** The server takes 20,000 characters for a note and 500 for a question. It counts
  Unicode code points, so the app counts `unicodeScalars` and not `Character`s.

### Who answers

`SwitchingAIService` picks. The choice is in Settings, and the device is the default.

| What happens | Who answers |
|---|---|
| No connection, no AI today, or the text is too long | The device, and the answer says why |
| The AI is busy, or its answer breaks | Nobody: the user chooses "Try again" or the device |
| Something breaks after the first words | Never the device by itself, because that would mix two answers |

### Cancelled is not finished

When the task that reads a stream is cancelled, `for try await` ends *without an error*. For
Ask that is right, because the user saw the text and chose to stop. For a summary it would save
half of one, so the repository calls `Task.checkCancellation()` before it saves.

### The same task again

The engine on the device always words a task the same way. The real AI words it differently every
time, so the text alone can't say whether a task is new. `TaskMatching` looks at the place in the
note: two quotes that overlap are the same task. Without a quote, the text is looked up in the
note. The closest pair is matched first, and no old task twice, so two tasks from one sentence
stay two.

- A ticked task of the real AI is never removed. A task shown twice is better than losing what the
  user did.
- When the device only stands in for the server, it finds less. Then the open tasks of the real AI
  stay too, as long as their words are still in the note.
- The device never writes over the words or the date of the real AI.

### Ask my notes

A question about all notes can only be answered by the server: it finds the right notes by meaning,
and the AI answers from those. So there is no fallback on the device, and the tab is only there
with a login.

- The first event has the sources. The answer refers to them as `[1]`, and the app shows only the
  ones that the answer really uses. A source is a button to the note.
- The last three finished questions and answers go along with a follow-up. A broken or stopped
  answer doesn't.
- The conversation is not saved on the device, and is gone after a restart.
- It works only after the user switches on *Ask all my notes*. The server saves that choice in the
  account, and refuses questions without it.

### Login

`NoteMindAPI` adds the access token to each request. When the server refuses it, one shared
request gets a new pair, because a refresh token works only once: two refreshes at the same time
would end the login. A refresh that fails without an answer from the server ends nothing.

### Never ship the key

The app talks to **our** server, and the server holds the key of the model:

- No API key in `Info.plist`, in source, in an `.xcconfig`, or in the asset catalogue. All of it
  ships inside the `.ipa` and all of it is extractable. (`Config/Local.xcconfig` only has the
  address of the server, which is not a secret.)
- Obfuscation is not a mitigation. It raises the effort from seconds to minutes.
- A leaked key is billed to you and revoked by you — and revoking it breaks every installed
  copy of the app until users update.
- Limits per user, prompts and the choice of the model are on the server, where they can change
  without a new version of the app.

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
- **NoteQA** — grounded answers come back verbatim; the right sentence is chosen; rare
  words outrank common ones; inflections and part-of-speech shifts both match; unanswerable
  questions, contentless questions and empty notes each hit their fallback.
- **AIRepository** — summaries persist and replace; extraction preserves `isDone` across
  re-runs and drops stale items; deleting a note cascades and republishes.
- **Chat** — both turns are recorded in order; a Stop mid-answer still records the question
  and the partial answer; conversations are scoped per note and cascade with it.
