# Contributing to NoteMind

Thanks for taking a look. NoteMind is a learning-oriented open-source project, so a change
that teaches something clearly is as welcome as one that fixes a bug.

## Getting set up

Requires **Xcode 16 or newer** (developed on Xcode 26) and an iOS 17+ simulator.

```bash
git clone https://github.com/<your-account>/NoteMind.git
cd NoteMind
open NoteMind.xcodeproj
```

There is nothing else to install — no package resolution and no API keys. The app has zero
third-party dependencies. Without a server address it has no login and answers on the device;
the README says how to add one. Never commit `Config/Local.xcconfig`.

Build and test from the command line the same way CI does:

```bash
xcodebuild test -scheme NoteMind -destination 'platform=iOS Simulator,name=iPhone 17'
```

## What the codebase expects of a change

These are the rules the existing code already follows. `docs/ARCHITECTURE.md` explains why.

1. **Views hold no business logic.** They render state and send intents to an
   `@Observable` view model.
2. **View models depend on use cases, not repositories.** A view model's dependency list
   should read as a list of things it can *do*.
3. **Repositories are protocols in `Domain/`, implemented in `Data/`.** Nothing above the
   protocol may know that SwiftData exists — in particular, no `@Query` in a view.
4. **`@Model` classes never leave the data layer.** Map them to `Sendable` domain structs
   at the boundary.
5. **Every async surface models its states explicitly** — loading, empty, loaded, error,
   plus whatever else is genuinely possible (a note can be deleted while open).
6. **UI-facing types are `@MainActor`; shared value types are `Sendable`.** The project
   builds in Swift 6 language mode with complete concurrency checking, and that stays on.
7. **Navigation is type-safe** via the `Route` / `SheetRoute` enums, and it belongs to the
   view — a view model reports that it finished, it does not pop a screen.

## Tests

Swift Testing, with `@Test("a readable sentence")` names. New behaviour needs a test.

- **Pure logic** (the AI engine, search) gets plain tests with no store and no actor.
- **Repositories** get tested against a real in-memory `ModelContainer`, not a fake.
- **View models** get driven through the real repositories.
- **No test uses the network.** `StubServer` plays the answers, and the files in
  `NoteMindTests/Contract/` are recorded from the real server. They are copies: never edit one
  to make a test pass.
- **Every wait must be bounded.** Use `waitUntil { … }` from `NoteMindTests/Support/`
  rather than an unbounded `await`. A stalled stream should fail an assertion, not hang the
  suite. Wait on the value you are asserting, not a proxy for it.

`docs/TESTING.md` covers the strategy and the traps that produced these rules.

## Comments

Comment the *why*, not the *what*. The bar the codebase sets: a comment should explain a
decision, a trade-off, or a non-obvious constraint. A comment that restates the line below
it is noise, and reviewers will ask for it to go.

## Commits

Conventional Commits — `<type>(<scope>): <message>`:

```
feat(notes): add note pinning
fix(ai): stop the extractor treating gerunds as imperatives
test(chat): cover cancellation mid-answer
docs(project): clarify the LLM swap path
refactor(core): extract the observation bookkeeping
```

Keep the subject line in the imperative mood and under ~72 characters.

## Pull requests

- One concern per PR.
- Fill in the PR template — especially *why*, and how you verified it.
- CI must pass: the workflow builds and runs the full suite on a simulator.
- Screenshots for anything that changes the UI. `docs/SCREENSHOTS.md` explains how to
  regenerate the documented set reproducibly.

## Reporting bugs and proposing features

Use the issue templates. For a bug, the single most useful thing you can include is the
exact steps that reproduce it and what you expected instead.

## Code of conduct

By participating you agree to the [Code of Conduct](CODE_OF_CONDUCT.md).
