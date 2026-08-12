# Roadmap

Version 1.0 is complete: notes with tags and search, an on-device assistant that
summarizes, extracts action items and answers grounded questions with streamed output, a
library-wide task list, tag management, settings, documentation and CI.

What follows is what a version 1.1 and beyond would sensibly contain. Everything here
respects the two constraints the project is built on: **it works offline on-device**, and
**the assistant never invents text the note doesn't contain.**

---

## Near term

### A UI smoke test
The one bug that reached the simulator was `TasksView` forgetting to call `start()` — a class
of failure unit tests structurally cannot see, because they call `start()` directly. A small
XCUITest that launches with `-seedDemoLibrary` and visits each tab would catch it. **This is
the highest-value item on the list**, because it closes a known gap rather than adding
surface area.

### Stale-output markers
Editing a note doesn't invalidate its summary, tasks or conversation, so the assistant's
output can silently describe text that no longer exists. The honest fix is a "generated
before your last edit" marker on the panel, not a silent re-run — the user should decide
whether it's worth regenerating.

### Task list filtering
Completed items stay in place forever. "Hide completed" and a sort control are the obvious
next steps; the group header already computes the progress that would drive them.

### Deliberate tag merging
Renaming a tag onto an existing name is currently rejected, which is the safe default but
leaves the user moving notes by hand. A separate, clearly-labelled merge action — with a
confirmation naming how many notes are affected — is the right shape.

---

## Medium term

### Predicate-backed search
Search filters an in-memory array. That's correct at note-library scale, keeps one reactive
source of truth, and makes search a pure function with ten fast tests. It won't hold for
thousands of notes. The swap point is a `search()` on `NoteRepository` backed by
`#Predicate`, plus the debounce that becomes justified once a query costs something.

### A `@ModelActor` background store
Everything runs on `mainContext`, which is right while reads are microseconds. Bulk import,
full-text indexing or an on-device embedding pass would change that. The upgrade is a
`@ModelActor` implementation behind the existing repository protocols — nothing above them
changes, which is the point of having them.

### Richer retrieval for Ask
Today it matches sentence-level, single-note, on term overlap. Three independent
improvements, in order of value:

1. **Sentence windows** so an answer can span two adjacent sentences.
2. **On-device embeddings** via `NLEmbedding`, so "Who's responsible for the migration?"
   matches "Priya owns the migration note" without a shared term. Still entirely local.
3. **Search the title**, not just the body — deferred in 1.0 because answers that are just
   the note's title read oddly, which needs a design answer first.

### Autosave in the editor
Explicit Save was chosen because it makes the save path one testable action. A notes app
should autosave. Worth revisiting now the editor has more to do.

### Undo
SwiftData supports an undo manager. Deletes are currently guarded by confirmation dialogs,
which is a weaker answer.

---

## Longer term

### A real LLM behind the existing protocol
The whole point of the `AIService` boundary. `docs/AI_ENGINE.md` has the complete swap path:
conform a new type, change one line in `AppEnvironment`, then handle what a local engine
never had — failure modes, real latency, cost and rate limiting, and a user-facing
disclosure that note text leaves the device.

**The key must live in a backend, never in the client.** Anything in the app bundle is
extractable, and a leaked key is billed to you and revoked by you — which breaks every
installed copy until users update. The minimum viable version is a thin authenticating proxy
that attaches the provider key server-side and forwards the stream.

### Share-sheet capture
A share extension to send text into NoteMind from anywhere. Fits the offline model cleanly.

### Widgets and Spotlight
A widget for today's open tasks, and `CoreSpotlight` indexing so notes are findable from
system search. Both are read-only projections of data the app already has.

### Sync
The obvious ask, and the one that most changes the project's character. CloudKit via
SwiftData's `.private` configuration is the natural route since it keeps data under the
user's own account rather than a server we operate. It would need a real answer for conflict
resolution on note bodies.

---

## Explicitly not planned

- **Generative rewriting or composing.** The assistant selects sentences the note already
  contains. That's what makes fabrication structurally impossible, and it isn't a limitation
  to be engineered away — it's the design.
- **Analytics or telemetry.** The app makes no network requests, and that's a feature.
- **Third-party dependencies.** Zero today, and first-party frameworks have covered
  everything so far.
- **An in-app API-key field.** Occasionally suggested as a shortcut to "real AI". It moves
  the key from the bundle to the user's device, which is no better, and it makes every user
  responsible for a credential they shouldn't have to hold.
