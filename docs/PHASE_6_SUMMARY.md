# Phase 6 — Documentation & CI

## Phase Goal

The app was finished at the end of Phase 5. This phase makes it a *repository* — something
another person can clone, understand, run, verify and contribute to without asking anyone a
question.

That's a real deliverable, not paperwork. A codebase nobody else can navigate has a fraction
of the value of the same code with a map. The specific things this phase adds are the ones a
newcomer needs in the first ten minutes: what does it look like, how is it laid out, how do I
run the tests, and what can I safely change.

It also does the unglamorous part: deleting the scaffolding. Comments across the codebase
referred to features "arriving in Phase 4" that had arrived. Those read as future work to
anyone who wasn't here for the build, so they had to go.

## What Was Implemented

**Reproducible screenshots**
- `DemoLibrary` — a DEBUG-only launch argument (`-seedDemoLibrary`) that boots the app on a
  throwaway in-memory store containing a coherent library: four notes, three tags, a
  summary, two sets of extracted tasks and a two-turn conversation. Timestamps are scripted,
  so the notes list shows a believable spread of ages rather than four notes all reading
  "now".
- Nine real screenshots in `docs/screenshots/`, captured from a build on an iPhone 17
  simulator: notes list, editor, both AI panels, the Ask conversation, tasks, tags, settings
  and dark mode. Downscaled to 720px wide, 2.1 MB total.
- `docs/SCREENSHOTS.md` documents each one and gives the exact commands to regenerate the
  whole set.

**Documentation**
- `docs/ARCHITECTURE.md` — the layers and their dependency direction, reactivity without
  `@Query`, the shared change broadcaster, where observation is deliberately *not* used, the
  concurrency model, the cancellation chain, and the SwiftData→Core Data mapping.
- `docs/TESTING.md` — the suite's shape, the four principles behind it, and the traps that
  produced them.
- `docs/LEARNING_NOTES.md` — every iOS/Swift concept in the app, grouped by topic, each with
  the reason it's there.
- `docs/INTERVIEW_NOTES.md` — questions this codebase can answer concretely, including the
  bugs and what they taught.
- `docs/ROADMAP.md` — what 1.1 would contain, and what is deliberately out of scope.
- README rewritten: screenshots near the top, a phase table linking each write-up, a
  navigable documentation index.

**Open-source file set**
- `LICENSE` (MIT), `CONTRIBUTING.md`, `CODE_OF_CONDUCT.md`, `CHANGELOG.md`, `SECURITY.md`.
- `.github/` — bug report and feature request templates, a PR template, and `ios-ci.yml`.

**Cleanup**
- Removed stale "arrives in Phase N" comments from five source files.

## iOS / Swift Concepts Demonstrated

**Screenshots as a build artifact.** Hand-tapped screenshots are unreproducible and go stale
silently. A launch argument that seeds a known state makes them regenerable by anyone, which
is the difference between documentation that survives a refactor and documentation that
quietly starts lying. The whole of `DemoLibrary` is `#if DEBUG`, and it uses its own
in-memory container and `UserDefaults` suite so running it can't touch real data.

**A deliberate decision about a warning flag.** `AppEnvironment.isUsingEphemeralStore` means
"the real database could not be opened", and Settings warns the user about it. The demo store
is *also* ephemeral — but intentionally so, and surfacing that warning would be a lie. The
demo environment passes `false`. Flags mean what they say, not what happens to be
structurally true.

**Discovering CI inputs rather than pinning them.** The first version of the workflow
hardcoded `iPhone 16` and `/Applications/Xcode_16.app`. Neither is guaranteed to exist on any
given runner image, and both fail in a way that looks like a code problem. The workflow now
picks the newest available iPhone simulator at runtime and uses the runner's default Xcode.
The discovery script was verified against real `simctl` output before committing.

**Making linting opt-in.** The SwiftLint job is a no-op until a `.swiftlint.yml` is
committed. Adding a linter to an existing codebase always produces a wall of violations; a
job that fails from day one gets ignored, and an ignored red build is worse than no build.

## Data Flow

The only new runtime path is the demo seeding, which deliberately reuses the production one
end to end:

```
launch with -seedDemoLibrary
   → DemoLibrary.makeEnvironment()      in-memory container + scripted clock
   → RootView .task
      → DemoLibrary.seedIfRequested()
           addTag ×3                    → NoteRepository  → SwiftData
           createNote ×4                → NoteRepository  → SwiftData
           summarizeNote                → AIRepository → AIService → SwiftData
           extractTasks ×2              → AIRepository → AIService → SwiftData
           askNote ×2 (stream drained)  → AIRepository → AIService → SwiftData
   → every screen renders from the same repositories the real app uses
```

Nothing is faked into place — the demo content goes through the real use cases, so a
screenshot showing extracted tasks is showing the extractor's actual output on that text.

## Important Files Added

| File | Purpose |
|---|---|
| `NoteMind/App/DemoLibrary.swift` | DEBUG-only seeded library for reproducible screenshots |
| `docs/screenshots/*.png` | Nine real captures from a running build |
| `docs/SCREENSHOTS.md` | Each screen, plus regeneration commands |
| `docs/ARCHITECTURE.md` | Layer-by-layer architecture and the decisions behind it |
| `docs/TESTING.md` | Testing strategy and the traps that shaped it |
| `docs/LEARNING_NOTES.md` | Every concept used, grouped by topic |
| `docs/INTERVIEW_NOTES.md` | Q&A grounded in this codebase |
| `docs/ROADMAP.md` | Post-1.0 plans and explicit non-goals |
| `LICENSE` | MIT |
| `CONTRIBUTING.md` | Setup, the rules the codebase follows, testing expectations |
| `CODE_OF_CONDUCT.md` | Contributor Covenant 2.1 |
| `CHANGELOG.md` | 1.0.0, including the notable bugs fixed during the build |
| `SECURITY.md` | Reporting process and an honest threat model |
| `.github/workflows/ios-ci.yml` | Build + test on a discovered simulator |
| `.github/PULL_REQUEST_TEMPLATE.md` | Includes "ran it in the simulator" as a checkbox |
| `.github/ISSUE_TEMPLATE/*.md` | Bug report and feature request |

Files changed: `NoteMindApp` (demo launch path), `README.md` (rewritten), and stale phase
comments removed from `SettingsStore`, `Streamer`, `SwiftDataAIRepository`, `Note` and
`NoteUseCases`.

## Important Types Added

| Type | Kind | Responsibility | Why it lives there |
|---|---|---|---|
| `DemoLibrary` | `@MainActor enum` | Seeds a known library for screenshots | `App/` — app-support tooling, not a feature |
| `DemoLibrary.ScriptedClock` | `final class: AppClock` | Timestamps the caller positions explicitly | Nested — it has no use outside seeding |

## Folder Structure Changes

New: `docs/screenshots/`, `.github/`, `.github/ISSUE_TEMPLATE/`, `.github/workflows/`.
The Swift source tree is unchanged — every folder planned in Phase 1 exists and holds real
code.

## Interview Notes

**Why build tooling just for screenshots?**

Because the alternative doesn't survive contact with a refactor. Hand-tapped screenshots
can't be reproduced, so when the UI changes they either get redone by hand or quietly start
misrepresenting the app. Making them a build artifact means anyone can regenerate the whole
set with a launch argument, and the content is identical every time because it comes from a
seeded store. It cost one DEBUG-only file.

**Doesn't demo-seeding code in the app bundle bother you?**

It isn't in the bundle. Every member of `DemoLibrary` is `#if DEBUG`, so the release build
contains an enum with two no-op functions. It also runs on its own in-memory container and
its own `UserDefaults` suite, so even in a debug build it cannot touch real notes or
settings. The alternative — a separate target or a UI-test-only harness — is more machinery
for the same result.

**Your CI hardcoded a device name at first. Why does that matter?**

Because it fails in a misleading way. A runner image that ships a different simulator set
produces a destination error that looks like a build problem, on a PR that changed nothing
related. Discovering the newest available iPhone at runtime makes the workflow survive image
updates, and I verified the discovery script against real `simctl` JSON rather than assuming
the shape.

**Why is the SwiftLint job allowed to do nothing?**

Because introducing a linter to an existing codebase produces hundreds of violations at once.
A job that's red from the day it lands trains everyone to ignore CI, which costs more than
the linting gains. Wiring it as opt-in means the day someone commits a config, it starts
working — and until then it doesn't lie about being enforced.

**What did the cleanup pass actually find?**

Comments in five files describing features as future work when they'd shipped —
"the picker lands in Phase 5", "Phase 4's Ask screen". They were accurate when written and
misleading afterwards, which is the failure mode of any comment that references a schedule
rather than the code. The fix was to describe what the code does now.

**What would you want reviewed first?**

`docs/ARCHITECTURE.md` and `docs/AI_ENGINE.md`, because they carry the decisions. The code is
readable, but the reasoning — why no `@Query`, why the repositories are `@MainActor`, why the
Ask transcript deliberately isn't reactive, why an API key can't ship in a client — is the
part worth arguing with.

## Learning Checklist

- ✅ Launch arguments as a testing/documentation seam, compiled out of release
- ✅ Scripted clocks for deterministic, believable seeded data
- ✅ Capturing simulator screenshots with `simctl io`, and sizing them for a repo
- ✅ GitHub Actions for an iOS app: `build-for-testing` / `test-without-building`, result bundles
- ✅ Discovering CI inputs instead of pinning them
- ✅ The open-source file set and what each file is actually for
- ✅ Writing an honest threat model for an app with no network layer
- ✅ Recognising and removing schedule-referencing comments

## Future Improvements

- **No UI test yet.** The most valuable remaining addition, and the roadmap says so: the one
  bug that reached the simulator (`TasksView` never calling `start()`) is exactly the class
  unit tests cannot see. An XCUITest that launches with `-seedDemoLibrary` and visits each
  tab would close it — and the seeding infrastructure this phase added is what makes that
  test easy to write.
- **Screenshots are captured by hand.** Seeding is automated; navigation and capture aren't.
  A UI test could take them, making the set regenerate in one command.
- **CI doesn't check documentation.** A link checker and a "screenshots newer than the last
  UI change" warning would both be cheap.
- **No release automation.** No tagging, no archive, no TestFlight upload. Out of scope for a
  portfolio project that isn't distributed, but it's the obvious next CI job.
- **SwiftLint isn't actually configured.** The job is wired and waiting; committing a config
  and fixing the initial violations is a self-contained follow-up.
