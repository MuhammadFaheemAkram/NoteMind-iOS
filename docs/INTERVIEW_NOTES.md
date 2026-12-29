# Interview Notes

Questions this codebase can answer concretely, with the answers it actually supports. Every
one points at real code rather than a textbook definition — that's the difference between
"I've read about SwiftData" and "I've shipped it."

---

## Architecture

**Walk me through the architecture.**

Four layers with dependencies pointing inward. Domain is plain Swift — value-type models,
repository protocols, use cases — and imports nothing but Foundation. Data implements those
protocols over SwiftData and maps `@Model` classes to domain structs at the boundary. Core
holds infrastructure: persistence, the AI engine, the design system, navigation. Feature is
one folder per screen, each a near-stateless view plus an `@Observable` view model. A single
composition root, `AppEnvironment`, builds everything once and reaches views through
SwiftUI's environment.

The rule that keeps it honest: nothing above the repository protocol may know SwiftData
exists. In particular, no `@Query` in a view.

**Why not just use `@Query`?**

It's two lines and it welds the view layer to the store. `@Query` only works inside a
`View`, so the filtering and deletion logic has to live in the view too, and none of it can
be tested without SwiftUI. Putting a protocol in between costs one file and buys unit tests,
a swappable store, and view models exercisable in about a second.

**Then how does the UI stay reactive?**

The repositories are the only writers, so they re-fetch and push to `AsyncStream`
continuations after every mutation. View models consume them in `for await` loops started
from `.task {}`. When two screens observe at once — the list and an open detail — both get
the same broadcast.

**Two repositories share a context and their data is linked. How does that work?**

A shared `StoreChangeBroadcaster`. Deleting a note cascades to its summary, tasks and
conversation, so if each repository only republished after its own writes, deleting through
`NoteRepository` would leave `AIRepository` publishing rows that no longer exist. Any write
wakes every listener; each re-reads its own slice. Deliberately coarse — at this scale the
re-read is microseconds.

**Why use cases when most of them are one line?**

So a view model's dependency list reads as things it can *do* rather than as a storage API,
and because they're the seam for cross-cutting behaviour. `SummarizeNoteUseCase` reads the
user's length preference, so neither the view model nor the engine knows the setting exists.

---

## Concurrency

**Why is the repository `@MainActor`?**

`ModelContext` isn't `Sendable` and belongs to the actor that created it. Both repositories
drive `container.mainContext`, so pinning them to the main actor is what makes it provably
safe under Swift 6 instead of needing `nonisolated(unsafe)`. For a local note library reads
are microseconds. If something expensive appeared — bulk import, full-text indexing — the fix
is a `@ModelActor` behind the same protocol, and nothing above the protocol changes.

**But the AI runs off the main actor?**

Yes. `AIService` is `nonisolated` and `FakeAIService` is a stateless `Sendable` struct taking
a `Sendable` `Note`, so the NaturalLanguage work happens on a background executor and only
finished text comes back to be stored. That's the practical reason the domain `Note` is a
struct: `@Model` types aren't `Sendable`, so they couldn't cross that boundary.

**How does the Stop button actually stop anything?**

Cancellation propagates down a chain: cancelling the consuming task makes `for await` return
nil, which terminates the `AsyncStream`, which fires `onTermination`, which cancels the
producing task, whose `Task.sleep` throws. No polling, no flags.

And because Swift never kills a task, the statements *after* the loop still run — which is
how the partial answer gets committed and persisted without any special-casing. What the
user saw is what ends up in the transcript.

**You joined two async streams. What went wrong?**

The tag manager derives usage counts from the tag stream and the note stream. It recomputed
as soon as the tag stream fired — which is before the note stream delivers — so every tag
briefly read "Not used yet". The fix is a readiness flag per stream and a guard in the
recompute. The general lesson: the first emission of one input isn't the same as being
ready.

A test caught it, but only after I fixed the test too — it was waiting on `tags.count == 1`,
which the tag stream alone satisfies. Wait on the value you're asserting, not a proxy.

---

## SwiftData

**What's the difference between `ModelContainer` and `ModelContext`?**

The container owns the schema and the store file and is `Sendable`. The context is a unit of
work — not `Sendable`, bound to its creating actor. And the one that cost me an afternoon:
**the context does not retain its container.** `mainContext` is owned by the container, so
holding only the context leaves it dangling. It worked in the app, because the composition
root held the container in a `let`, and crashed every single test, because the test factory
built the container as a local. `EXC_BREAKPOINT` inside SwiftData with no message — I found
it by reading the `.ips` crash report.

**Why separate `@Model` from your domain model?**

Three reasons. `@Model` classes aren't `Sendable`, so they can't reach the actor the AI runs
on. They're bound to a context, so passing one around risks faults after that context goes
away. And they couple the domain to the schema — a column rename would ripple into every
view model.

**How did you choose delete rules?**

By what the data means. A summary or an extracted task has no existence apart from its note,
so those cascade. A note has plenty of existence apart from a label, so deleting a tag
nullifies and the note keeps its content. Applying one rule uniformly would get one of those
wrong.

---

## The AI

**Is it a real language model?**

The one behind the server is; the engine on the device isn't, and the app says so on the
Settings screen. That one is rule-based and statistical text
analysis on Apple's NaturalLanguage framework. Summarize ranks the note's own sentences by
term-frequency salience. Extract Tasks finds checkbox lines, marker words and imperative
sentences. Ask reduces the question to content terms and scores sentences by IDF-weighted
overlap.

The app started without a model for the reason that matters: **an API key cannot ship in a
client.** Anything in the bundle is extractable, and obfuscation only changes how long it takes.
So the real AI came later, with a backend that holds the key. The engine on the device stayed as
the default and for the times without a connection.

**How do you stop it fabricating?**

The engine on the device: by making it structurally unable to. It selects sentences; it never composes new ones. The
only strings it can emit that aren't from the note are two fixed fallback messages, and
`NoteQA.isFallback` tells the chat bubble to withhold the "grounded in this note"
attribution from those — the first version claimed attribution for the not-found message,
which was a small lie worth fixing. A test asserts the property directly: every answer must
be exactly some of the note's own sentences, joined.

**What does NaturalLanguage actually buy you?**

Sentence segmentation that survives abbreviations and decimals, part-of-speech tagging to
drop function words, and lemmatisation so "ships" and "shipping" both count as "ship".

Two places it earns its keep beyond the obvious. Imperative detection: tagging the first word
as a verb isn't enough, because "Meeting ran long" opens with one — the extra condition is
that the word equals its own lemma, true of base-form imperatives and false of inflected
forms. And retrieval matching on lemma *and* surface form, because "marketing" lemmatises to
`marketing` as a noun in a note and `market` as a verb in a question, so lemma-only matching
misses the pair.

**How would you swap in a real LLM?**

It is done: `RemoteAIService` conforms to `AIService`, and `SwitchingAIService` picks between it
and the engine on the device. The views stayed, but the protocol had to change in one point: its
stream can fail now. That was the real work — a broken answer must not be saved, a cancelled
loop ends without an error and looks finished, and the device may only take over before the
first word. `docs/AI_ENGINE.md` covers all of it.

**Why no two-way sync?**

Because then two phones can change the same note offline, and somebody has to decide who wins. Here
the server has the notes and a change goes there first, so there is one truth and no conflict. The
price is honest: without a connection the notes can be read but not changed.

**An AI gives a task other words on every run. How does a ticked one stay ticked?**

By the place in the note. The server checks that each task has an exact quote, and two quotes that
overlap are the same task.

---

## SwiftUI

**Why `@Observable` over `ObservableObject`?**

Property-level change tracking. `ObservableObject` fires one `objectWillChange` for the whole
object, so every observer redraws on any change. `@Observable` records which properties a
view read during `body` and invalidates only those.

**How do you inject dependencies?**

Constructor injection into one composition root, passed down through SwiftUI's environment.
Dependencies are protocols, so tests substitute fakes by building a different
`AppEnvironment`. Notably I used Observation-based injection rather than an `EnvironmentKey`
— a `@MainActor` type can't supply a `defaultValue` from a `nonisolated` static under Swift
6, so the classic approach doesn't compile for exactly the types you most want to inject.

**What makes your navigation type-safe?**

The path is `[Route]`, a compile-checked enum, with one `navigationDestination`. Adding a
case forces you to handle it. Routes carry IDs rather than model objects, so they stay valid
after a reload and could be persisted or deep-linked. Pushes and sheets are separate enums
because they're different operations, and each tab owns its own router so tab histories stay
independent.

**Is there anything you deliberately *didn't* make reactive?**

The Ask transcript. The in-flight answer only exists in `streamingText` until it completes,
so a reactive transcript would clear the draft and receive the persisted turn as two
separate updates — one frame showing neither, which reads as a flicker. Loading history once
and appending locally makes it one atomic update. It's safe specifically because nothing
else in the app writes chat turns; with a second writer, observing would be right and the
flicker would need solving another way.

---

## Testing

**What's your testing strategy?**

Pure logic gets pure tests — the AI engine takes strings and returns strings, so those suites
need no store, no actor and no async. Repositories are tested against a real in-memory
`ModelContainer` rather than a hand-written fake, because a fake would have passed happily
while the real SwiftData code crashed. View models are driven through the real repositories,
so the tests cover the whole reactive path.

**Anything unusual in how you write async tests?**

Every wait is bounded. An unbounded `await` on a stream that stops delivering doesn't fail —
it hangs with no output, and the runner restarts the bundle and retries until it gives up.
That's far more expensive to diagnose than an assertion failure. There's a `waitUntil` helper
with a turn cap and a `StreamProbe` that collects emissions, so a stalled stream produces a
readable failure.

**What's a bug your tests couldn't catch?**

`TasksView` never called `start()`, so the screen sat on "Loading tasks…" forever — while
`TasksViewModel` was fully covered, because the tests call `start()` directly. Found it in
the simulator, then grepped every view model with a `start()` to confirm the other five were
wired. It's the honest argument for actually running the app, and for a UI smoke test, which
is on the roadmap.

---

## Product judgement

**Why does renaming a tag onto an existing name fail instead of merging?**

Merging silently changes which notes carry which label, and there's no undo. The user asked
to rename one tag, not combine two. Rejecting with a clear message keeps the destructive
option in their hands. A deliberate, clearly-labelled merge action would be fine; making
rename do it implicitly wouldn't.

**Why doesn't search debounce?**

Debounce exists to protect an expensive operation. Filtering an in-memory array isn't
expensive — a delay would only make typing feel laggy. Debounce belongs on a network call or
a predicate fetch. When search moves to a predicate-backed query, the debounce goes in with
it.

**Why is the typing animation artificial, and is that dishonest?**

The engine knows its whole answer immediately, so the pacing is presentation, not progress —
and the Settings screen says exactly that. It's there so the interface is the one a real
streaming model would need, which is what makes the swap a one-line change. It's also scoped:
Summarize and Extract Tasks are drained in one go, so they run at zero delay. Slowing down a
result nobody watches would be latency theatre.

**What would you do differently?**

Search and the task grouping are both in-memory, correct at note-library scale and documented
as scale-limited — I'd want a predicate-backed query before this held thousands of notes.
Summaries and conversations can outlive the text they came from; editing a note doesn't mark
its answers stale, and a "generated before your last edit" marker would be more honest than
silently re-running. And I'd add a small XCUITest smoke suite, because the one bug that
reached the simulator was exactly the class unit tests can't see.
