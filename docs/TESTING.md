# Testing

311 tests, Swift Testing, running in a few seconds. This document covers what's tested,
how, and — more usefully — the traps that shaped the approach.

```bash
xcodebuild test -scheme NoteMind -destination 'platform=iOS Simulator,name=iPhone 17'
```

## The shape of the suite

| Suite | Covers | Needs a store? |
|---|---|---|
| `AI/SummarizerTests` | Extractive summarization | No |
| `AI/TaskExtractorTests` | Action-item detection | No |
| `AI/NoteQATests` | Grounded question answering | No |
| `AI/StreamerTests` | Chunking and cancellation | No |
| `Domain/SearchNotesUseCaseTests` | Text and tag filtering | No |
| `Core/RouterTests` | Navigation path | No |
| `Core/SettingsStoreTests` | Preferences and fallbacks | No |
| `Core/StringTextTests` | Text utilities | No |
| `Data/NoteRepositoryTests` | Notes and tags CRUD, ordering, observation | In-memory |
| `Data/AIRepositoryTests` | Summaries, tasks, cascade delete | In-memory |
| `Data/ChatRepositoryTests` | Streaming, persistence, partial answers | In-memory |
| `Feature/NotesListViewModelTests` | List state, filters, reactivity | In-memory |
| `Feature/NoteEditorViewModelTests` | Create, edit, tag handling | In-memory |
| `Feature/NoteDetailViewModelTests` | Load, AI actions, deletion | In-memory |
| `Feature/AskNoteViewModelTests` | Transcript, streaming, Stop | In-memory |
| `Feature/TasksViewModelTests` | Grouping, progress, toggle, delete | In-memory |
| `Feature/TagManagerViewModelTests` | Usage counts, rename, delete | In-memory |
| `AI/SwitchingAIServiceTests` | Who answers, and when the device takes over | No |
| `Remote/ContractTests` | Every recorded stream, error and request of the server | No |
| `Remote/NoteMindAPITests` | One shared refresh, Stop, time limits | No |
| `Remote/ServerConfigTests` | The address of the server | No |
| `Data/LoginStoreTests` | Login, log out, a new installation, the Keychain | No |
| `Data/RealAIRepositoryTests` | What is saved when an answer breaks or is stopped | In-memory |
| `Data/StoreMigrationTests` | Opening a store from version 1.0 | On disk |
| `Data/AccountNotesTests` | The server first, a login that brings notes along, another user, deleting the account | In-memory |
| `Domain/TaskMatchingTests` | The same task in other words, dates, sources, long notes | No |
| `Feature/AskMyNotesViewModelTests` | Answer, Stop, try again, follow-ups, thumbs | No |
| `Feature/RealAIViewModelTests` | Try again, the way out to the device, notices | In-memory |
| `Feature/LoginViewModelTests` | Mistakes in the form, errors of the server | No |

## Principles

### Test the real thing, not a fake of it

Repository tests run against a real `ModelContainer` with
`ModelConfiguration(isStoredInMemoryOnly: true)` — no disk, no shared state, a fresh store
per test. A hand-written fake repository would pass happily while the real SwiftData code
crashed, which is exactly what happened before these tests existed.

View model tests are driven through the real repositories for the same reason: they cover
the whole reactive path — write, broadcast, re-read, new state — rather than a mock's
approximation of it.

### Keep pure logic pure

The AI engine takes strings and returns strings. No store, no actor, no async. That's why
`SummarizerTests`, `TaskExtractorTests` and `NoteQATests` are plain structs whose tests run
in microseconds, and it's a large part of why the whole suite finishes in about a second.

It also makes the strongest assertions possible. `NoteQATests` asserts that every answer is
*exactly* some of the note's own sentences joined together — the anti-fabrication guarantee,
enforced by a test rather than a promise.

### Play the real server, never call it

`NoteMindTests/Contract/` has what the server really sends and expects, recorded by its own
tests. The files are copies from the repository of the server: never edit one to make a test
pass. `StubServer` plays them through a custom `URLProtocol`, cut at every byte, and says what
the app sent and whether it closed the connection. `AccountServer` builds on it: a server with one
account that remembers its notes, and that can be told to fail.

### Every wait must be bounded

This is the rule that matters most, and it was learned the hard way.

`NoteMindTests/Support/TestSupport.swift` provides:

- **`waitUntil { condition }`** — yields the main actor until the condition holds, up to a
  turn cap.
- **`StreamProbe`** — consumes an `AsyncStream` into an array, with `waitFor(count:)`.
- **`settle()`** — yields a fixed number of times when there's no specific condition.
- **`FixedClock`** — a controllable "now" so timestamp assertions are exact.

An unbounded `await` on a stream that stops delivering doesn't fail — it hangs, with no
output, and Xcode's runner restarts the bundle and retries until it gives up. That is far
more expensive to diagnose than an assertion failure. Bounded waits turn a hang into a
readable failure.

**Wait on the value you are asserting, not a proxy for it.** A test waiting for
`tags.count == 1` before asserting a tag's *note count* was satisfied by the tag stream
alone, before the note stream had delivered — so it asserted against a half-built value.
That test found a real bug, but only after the wait condition was corrected.

### Serialize the suites that share the main actor

Swift Testing runs tests in parallel by default. Suites that drive `@MainActor` view models
and advance by yielding are marked `@Suite(.serialized)`, because competing main-actor work
makes those yields unpredictable.

### Async tests, concretely

```swift
private func withStarted(
    _ viewModel: TasksViewModel,
    _ operation: (TasksViewModel) async throws -> Void
) async throws {
    let task = Task { await viewModel.start() }
    await waitUntil { viewModel.state != .loading }
    try await operation(viewModel)
    task.cancel()
}
```

`start()` runs forever by design, so it goes in a task, the test waits for the first state,
asserts, and cancels.

### Testing cancellation

By doing what the UI does — `break` out of the `for await`:

```swift
for await chunk in ai.ask(note: note, question: "…", chunkDelay: .milliseconds(20)) {
    chunks.append(chunk)
    if chunks.count == 2 { break }   // terminates the stream
}
```

Then assert both that fewer chunks arrived than the full answer, *and* that the partial
answer was persisted — cancellation is cooperative, so the code after the loop still runs,
and that behaviour is part of the contract.

## Traps worth knowing

**`#expect(try …)` doesn't compile inside closures.** Bind first, then assert:

```swift
let value = try repository.note(id: id)
#expect(value == nil)
```

**A `ModelContext` doesn't retain its `ModelContainer`.** A test factory that builds the
container as a local and returns only a repository leaves a dangling context, which traps
inside SwiftData on the first insert with no error message. Anything holding a context must
hold its container. This crashed every SwiftData test until it was found by reading the
`.ips` crash report in `~/Library/Logs/DiagnosticReports/`.

**The host app's `@main` runs during unit tests.** `NoteMindApp` detects the test
environment and builds nothing, so the suite doesn't open the real on-disk store or add a
second `ModelContainer` to the process.

**The simulators of iOS 27 have no word analysis.** `NLTagger` calls every word "OtherWord"
there, because Apple's language files are missing. Real devices and older simulators have them.
Seven tests of the engine on the device need them and are skipped without them
(`LanguageAssets`). Their expected values didn't change.
Two more, "Inflected verbs at the start don't count as imperatives" and "Matching folds
inflections", sometimes fail in a full run there and pass alone. It was so before the voice notes
too. The cause is probably the same, but not proven.

**`URLSession` holds back the first bytes** of an answer without a content type. `StubServer`
always sends one, or a stream that stays open would never deliver.

**Unit tests can't see a login screen that comes up behind an open sheet.** All tests were
green. It was found in the simulator, by ending the login while Ask was open.

**Unit tests can't catch a view that forgets to call `start()`.** `TasksViewModel` was fully
covered while `TasksView` sat on "Loading tasks…" forever, because the tests call `start()`
directly. Run the screens in the simulator; the PR template asks for it.

## What isn't covered

- **No UI tests.** Views are deliberately thin, and the behaviour worth asserting lives in
  view models that are tested directly. The gap is real, though — see the `start()` bug
  above — and a small XCUITest smoke suite is on the roadmap.
- **No snapshot tests.** Layout is verified by eye and by the screenshots in
  `docs/SCREENSHOTS.md`, which are reproducible from a seeded demo library.
- **No performance tests.** Nothing in the app is performance-sensitive at note-library
  scale; the in-memory search and grouping are documented as scale-limited in the phase
  summaries.
- **The microphone.** `VoiceNoteViewModel` is tested with a recorder that records nothing.
  `MicrophoneRecorder` itself is only tried by hand, because a test would bring up iOS's question.
