# Learning Notes

Every iOS and Swift concept NoteMind uses, with the reason it's there. The per-phase
summaries (`PHASE_1_SUMMARY.md` … `PHASE_6_SUMMARY.md`) tell the story in order; this is the
reference version, grouped by topic.

---

## Observation

### `@Observable` instead of `ObservableObject`

Every view model, the router, the settings store and the composition root are `@Observable`
classes. The difference that matters is granularity: `ObservableObject` fires one
`objectWillChange` for the whole object, so every observing view redraws on any change.
`@Observable` records which properties a view actually read during `body` and invalidates
only those views. No `@Published`, no `objectWillChange`, and plain `var` works.

### Property observers still work

`didSet` survives the macro — it's moved onto the generated backing storage. `NotesListViewModel`
uses it so assigning `query` both notifies SwiftUI and re-runs the filter.

### Observation-based environment injection

```swift
.environment(appEnvironment)                       // keyed by type
@Environment(AppEnvironment.self) private var env  // read back
```

This avoids writing an `EnvironmentKey`, which matters more than it sounds: a `@MainActor`
type cannot supply a `defaultValue` from a `nonisolated` static property under Swift 6, so
the classic approach doesn't compile for exactly the types you most want to inject.

### `@Bindable`

For a two-way `Binding` into an `@Observable` object the view doesn't own:

```swift
@Bindable var settings = environment.settingsStore
Picker(selection: $settings.appearance) { … }
```

### `@State` holding a view model

Feature views take their view model in `init` and store it with `State(wrappedValue:)`.
SwiftUI keeps the first instance across re-renders, so the view model survives while the
parent's `body` re-runs.

---

## Swift 6 concurrency

The project builds in Swift 6 language mode with `SWIFT_STRICT_CONCURRENCY = complete` and
`SWIFT_DEFAULT_ACTOR_ISOLATION = nonisolated`, so isolation is stated rather than inferred.

### `@MainActor` and `Sendable`, deliberately

- UI-facing types are `@MainActor`: view models, repositories, settings, router, DI root.
- Values crossing boundaries are `Sendable`: every domain model, `AppError`, `AICapability`.
- The AI engine is `nonisolated`, so its analysis runs off the main actor.

That last point is the practical reason `Note` is a `struct` and not the SwiftData `@Model`
class: `@Model` types aren't `Sendable`, so they can't cross to the actor doing the work.

### `AsyncStream` as a reactive interface

Repositories publish changes as `AsyncStream`s rather than exposing the store:

```swift
AsyncStream { continuation in
    let token = UUID()
    observers[token] = continuation
    continuation.yield(currentValue())
    continuation.onTermination = { _ in /* hop to main actor, remove observer */ }
}
```

View models consume them in `for await` loops started from `.task {}`. The same primitive
carries AI output token by token — one abstraction, two very different uses.

### Cooperative cancellation, end to end

```
Task.cancel() → for await returns nil → stream terminates
              → onTermination → producing task cancelled
              → Task.sleep throws → producer loop exits
```

Swift never kills a task; it asks it to stop, and the statements *after* the suspension
point still run. That's how a stopped answer commits the text it had already streamed with
no special-casing at all.

### Structured concurrency in a view model

The pattern used by every view model consuming more than one stream: one `for await` as the
outer loop, a child `Task` for the second stream, and a `defer` that cancels it. Cancelling
the outer task ends the loop and tears the child down with it.

### Joining independent streams

`TasksViewModel` and `TagManagerViewModel` derive their state from two streams. The
non-obvious part: **both must have delivered before you publish anything.** The first
emission of one input is not "ready" — publishing early showed every tag as unused for a
frame. Both keep a `has…` flag per stream and guard the recompute.

---

## SwiftData

### `@Model`, relationships and delete rules

```swift
@Model final class NoteEntity {
    @Relationship(inverse: \TagEntity.notes) var tags: [TagEntity]
    @Relationship(deleteRule: .cascade, inverse: \NoteSummaryEntity.note) var summary: NoteSummaryEntity?
}
```

Delete rules are a modelling decision, chosen per relationship rather than applied
uniformly. AI output **cascades** — a summary has no meaning without its note. A tag
**nullifies** — a note without a label is still a note.

### `ModelContainer` vs `ModelContext`

The container owns the schema and the store file and is `Sendable`. The context is a unit of
work: not `Sendable`, bound to the actor that created it. This single fact drives the whole
data layer's isolation.

**And the context does not retain its container.** `mainContext` is *owned by* the
container, so anything holding the context must hold the container too — otherwise it
dangles and traps inside SwiftData with no error message. This crashed every test in the
suite until it was found by reading the crash report.

### In-memory stores for tests

`ModelConfiguration(isStoredInMemoryOnly: true)` gives each test a private store. Real
SwiftData, no disk, no shared state.

### Explicit mapping

`@Model` → domain struct conversion is written by hand in `Data/Mapper/`. Explicit so a
schema change can't quietly reshape the domain, and so managed objects never escape the
data layer.

---

## SwiftUI

- **`NavigationStack(path:)`** bound to a type-safe `[Route]`, with one
  `navigationDestination(for:)`. Routes carry IDs, not model objects, so they stay valid
  across reloads.
- **`.sheet(item:)`** from an optional `Identifiable`, so a sheet's identity and content
  come from one value.
- **`.task {}`** ties an async loop to a view's lifetime — SwiftUI cancels it on disappear.
- **`@FocusState`** for keyboard focus in the editor and the ask input.
- **`ScrollViewReader`** to keep streaming text pinned to the bottom.
- **`Text` concatenation** — `Text(text) + Text(" ▌")` composes into one `Text`, so the
  streaming caret sits at the end of the last line instead of wrapping onto its own.
- **`TextEditor` has no placeholder**, so one is layered behind it with `allowsHitTesting(false)`.
- **`List` with `.swipeActions`**, interactive section headers, and `.listRowBackground` for
  a card look.
- **Design tokens** — `Theme.Spacing.md` rather than `12`, and system colours as the base, so
  light mode, dark mode, increased contrast and Dynamic Type all work without a second set
  of assets.

---

## NaturalLanguage

Apple's first-party text framework does the linguistics for the assistant.

- **`NLTokenizer(unit: .sentence)`** — sentence segmentation that survives abbreviations,
  decimals and quotes, which splitting on `.` does not.
- **`NLTagger` with `.lexicalClass`** — keeps nouns, verbs and adjectives, drops the
  articles and pronouns that appear in every sentence and therefore distinguish none.
- **`NLTagger` with `.lemma`** — folds inflections, so "ships", "shipped" and "shipping" all
  count toward `ship`.

Two non-obvious uses:

**Imperative detection.** A first word tagged as a verb isn't enough — "Meeting ran long"
opens with one too. The extra condition is that the word must equal its own lemma, which is
true of base-form imperatives (`ship` → `ship`) and false of inflected forms
(`meeting` → `meet`). One check, most false positives gone.

**Lemma *and* surface form.** A word's lemma depends on how it parsed: "Marketing" is a noun
in a note (lemma `marketing`) and a verb in a question (lemma `market`). Matching on lemmas
alone misses that pair entirely. Indexing both forms keeps inflection-folding and removes
the part-of-speech mismatch.

`NLTagger` isn't `Sendable`, so it's created inside each call rather than stored — which is
what keeps the engine a stateless `Sendable` struct.

---

## Information retrieval

**Term-frequency salience** ranks sentences for Summarize: the sum of its content lemmas'
document frequencies, divided by `√(length)`. The damping matters — long sentences carry
more information but not proportionally more, and an undamped total just returns the longest
sentence every time.

**Inverse document frequency** ranks sentences for Ask:
`log(1 + sentences / (1 + sentencesContaining(term)))`, computed over the note's own
sentences because the task is choosing between *those*. A term in every sentence contributes
nothing to the choice; a term in one is highly diagnostic.

Both are extractive: they select, they never compose. That's what makes fabrication
structurally impossible rather than merely discouraged.

---

## Architecture patterns

- **Repository behind a protocol** in the domain layer, implemented in the data layer.
- **Use cases** naming one intent each, so a view model's dependencies read as capabilities.
- **Composition root** — everything built once in `AppEnvironment`; no singletons.
- **Explicit state enums** per screen, including the easy-to-forget cases like
  `NoteDetailState.missing` for a note deleted while open.
- **UI models** (`TaskGroup`, `TagUsage`) scoped to a feature, justified when they carry a
  join the domain genuinely doesn't have.
- **Derive, don't denormalise** — a task's group header is its note's *current* title, so a
  rename can't leave it stale.
- **Options vs parameters** — `AICapability` describes what the answer is, `AIRunOptions`
  describes how it's delivered. Both passed per call, which is what keeps the engine
  stateless and therefore trivially `Sendable`.

---

## Testing

Swift Testing throughout: `@Test("a readable sentence")`, `#expect`, `#require`, struct
suites, `@Suite(.serialized)` for main-actor suites.

The rule that mattered most: **every wait is bounded.** An unbounded `await` on a stream
that stops delivering hangs with no output; a bounded one fails an assertion you can read.
And wait on the value you're asserting, not a proxy for it — a wait on the wrong condition
hid a real bug behind a passing test.

`docs/TESTING.md` has the full strategy and the traps.

---

## Checklist

- ✅ `@Observable`, property-level observation, `@Bindable`, environment injection
- ✅ Swift 6 strict concurrency: `@MainActor`, `Sendable`, `nonisolated`
- ✅ `AsyncStream` for reactive data *and* for streaming output
- ✅ Cooperative cancellation via `onTermination`, and committing partial work
- ✅ Structured concurrency: `.task {}`, child tasks, `defer` teardown
- ✅ Joining independent async streams with readiness guards
- ✅ SwiftData `@Model`, relationships, delete rules, in-memory containers
- ✅ Object-lifetime rules around `ModelContainer` / `mainContext`
- ✅ Repository + use case layering; composition-root DI
- ✅ Type-safe navigation; sheets vs pushes
- ✅ NaturalLanguage: tokenization, POS tagging, lemmatisation
- ✅ Extractive summarization and IDF-weighted retrieval
- ✅ Design tokens, Dynamic Type, automatic light/dark
- ✅ Swift Testing with bounded async waits
- ✅ GitHub Actions CI for an iOS app
