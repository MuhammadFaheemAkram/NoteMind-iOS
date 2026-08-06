# Phase 1 — Foundation

## Phase Goal

Before a single note exists, an app needs a skeleton that later features can hang off
without rewriting each other. This phase builds that skeleton: how the app is configured,
how it looks, how dependencies reach the screens that need them, and how you get from one
screen to another.

The problem it solves is the one that bites in phase four, not phase one. If dependencies
are created inside views, the AI service can't be swapped for a fake in tests. If navigation
is expressed as `NavigationLink(destination:)` scattered through the view tree, you cannot
deep-link into a note or restore state. If colours and spacing are typed in by hand, dark
mode becomes a hunt through fifty files. Doing this first is cheap; retrofitting it is not.

In iOS architecture terms, this phase creates the **composition root**, the **design
system**, and the **navigation layer** — the three things that sit outside any single
feature and are shared by all of them.

## What Was Implemented

**Project configuration**
- Deployment target moved to **iOS 17.0**, Swift language mode set to **6.0**, and
  `SWIFT_STRICT_CONCURRENCY = complete` on both Debug and Release.
- `SWIFT_DEFAULT_ACTOR_ISOLATION = nonisolated`, so isolation is stated explicitly on the
  types that need it rather than inferred everywhere.
- Added a **`NoteMindTests`** unit-test target (Swift Testing) and a **shared scheme**, so
  `xcodebuild test` works from the terminal and, in Phase 6, from CI.

**App shell**
- `NoteMindApp` builds one `AppEnvironment` and injects it into the SwiftUI environment.
- `RootView` renders a `TabView` with **Notes / Tasks / Settings**, tints it with the theme
  accent, and applies the user's appearance preference to the whole app.
- Each tab owns its own `Router` and `NavigationStack`, so tab histories stay independent.

**Design system**
- `Theme` — spacing, corner radius, palette, typography and animation tokens in one file.
- Components: `NMButton` (primary / secondary / AI / destructive, with a loading state),
  `TagChip`, `SearchField`, `LoadingView`, `ErrorView`, `EmptyStateView`, plus a temporary
  `PlaceholderScreen` used by unbuilt screens.
- `Color(hex:)` so tag colours can round-trip through persistence as strings.

**Dependency injection**
- `AppEnvironment` is the single composition root, with `live()` and `preview()` factories.
  It currently holds `SettingsStore` and an `AppClock`; repositories, the SwiftData
  container and `AIService` join it in later phases without changing how views reach them.

**Navigation**
- `Route` (push destinations), `SheetRoute` (modal destinations) and `AppTab` (tab roots)
  are separate enums, because presenting and pushing are different operations.
- `Router` is an `@Observable` wrapper over one `NavigationStack` path with
  `push` / `pop` / `popToRoot` / `present` / `dismissSheet`.

**Settings**
- `SettingsStore` is the only type in the app that touches `UserDefaults`. Appearance
  (System / Light / Dark) is wired end to end and persists across launches.

**Common utilities**
- `AppError` — one error type the UI can render, regardless of which layer produced it.
- `AppClock` / `SystemClock` — an injectable time source so timestamps are testable.
- `String.trimmed` / `isBlank` / `snippet(limit:)` and `Date.relativeDescription` /
  `shortDateTime`.

**Tests** — 13 Swift Testing cases across `RouterTests`, `SettingsStoreTests` and
`StringTextTests`.

## iOS / Swift Concepts Demonstrated

**`@Observable` (Observation framework).** `Router`, `SettingsStore` and `AppEnvironment`
are all `@Observable` classes. Unlike `ObservableObject`, there is no `@Published` and no
`objectWillChange`; SwiftUI tracks the individual properties a view actually reads, so a
view that only reads `router.path` doesn't redraw when `presentedSheet` changes.

**Observation-based environment injection.** `.environment(environment)` stores the object
keyed by its type, and `@Environment(AppEnvironment.self)` reads it back. This avoids
writing an `EnvironmentKey` with a `defaultValue` — which matters here, because a
`@MainActor` type cannot supply a `defaultValue` from a `nonisolated` static property under
Swift 6.

**`@Bindable`.** `SettingsView` needs a two-way `Binding` into an `@Observable` object it
did not create. `@Bindable var settings = environment.settingsStore` produces `$settings.appearance`
for the `Picker`.

**`@MainActor` and `Sendable`.** UI-facing types (`Router`, `SettingsStore`,
`AppEnvironment`) are `@MainActor`. Values that cross isolation boundaries (`Route`,
`AppAppearance`, `AppError`, `AppClock`) are `Sendable`. Under Swift 6 strict concurrency
this is checked at compile time, not discovered at runtime.

**Type-safe navigation.** `NavigationStack(path:)` bound to `[Route]`, with a single
`navigationDestination(for: Route.self)` that maps a route to a screen. Any view can call
`router.push(.noteDetail(noteID:))` without importing the destination view.

**Protocol-based dependency injection.** `AppClock` is a protocol with `SystemClock` as the
production implementation. Constructor injection plus one composition root means no
singletons and no service locator.

**Design tokens.** Semantic constants (`Theme.Spacing.md`) instead of literals, and system
colours instead of hardcoded RGB — so light/dark, increased contrast and Dynamic Type work
without per-screen effort.

**Swift Testing.** `@Test("readable name")` with `#expect(...)`, suites as plain structs,
and `@MainActor` on suites that touch main-actor types.

## Data Flow

Phase 1 has no repositories yet, so the flow is short — but the shape is the one every later
phase extends:

```
SwiftUI View  ──intent──▶  Router / SettingsStore  ──▶  UserDefaults
     ▲                            │
     └──── observed state ────────┘

RootView reads environment.settingsStore.appearance
   → maps AppAppearance → ColorScheme?
   → .preferredColorScheme() re-renders the whole tab shell
```

Injection path:

```
NoteMindApp
  └─ AppEnvironment.live()          // composition root, built once
       └─ .environment(environment) // Observation-based injection
            └─ RootView
                 ├─ NotesTab    → Router → NavigationStack → NotesListView
                 ├─ TasksTab    → Router → NavigationStack → TasksView
                 └─ SettingsTab → Router → NavigationStack → SettingsView
```

## Important Files Added

| File | Purpose |
|---|---|
| `NoteMind/App/NoteMindApp.swift` | App entry point; builds and injects `AppEnvironment` |
| `NoteMind/App/RootView.swift` | Tab shell, per-tab routers, and the single route→screen mapping |
| `NoteMind/DI/AppEnvironment.swift` | Composition root with `live()` and `preview()` wirings |
| `NoteMind/Core/Navigation/Route.swift` | `Route`, `SheetRoute` and `AppTab` enums |
| `NoteMind/Core/Navigation/Router.swift` | Observable navigation-path controller |
| `NoteMind/Core/Storage/SettingsStore.swift` | The only `UserDefaults` touchpoint in the app |
| `NoteMind/Core/Common/AppError.swift` | Single user-facing error type |
| `NoteMind/Core/Common/Clock.swift` | `AppClock` protocol + `SystemClock` |
| `NoteMind/Core/Common/Extensions/String+Text.swift` | `trimmed`, `isBlank`, `snippet(limit:)` |
| `NoteMind/Core/Common/Extensions/Date+Formatting.swift` | Relative and short date formatting |
| `NoteMind/Core/DesignSystem/Theme.swift` | Spacing, radius, palette, typography, motion tokens |
| `NoteMind/Core/DesignSystem/Color+Hex.swift` | Hex string → `Color`, for persisted tag colours |
| `NoteMind/Core/DesignSystem/AppAppearance+UI.swift` | Maps the domain enum to `ColorScheme` |
| `NoteMind/Core/DesignSystem/Components/NMButton.swift` | The app's one button component |
| `NoteMind/Core/DesignSystem/Components/TagChip.swift` | Tag pill: display, filter and editable modes |
| `NoteMind/Core/DesignSystem/Components/SearchField.swift` | Inline search box |
| `NoteMind/Core/DesignSystem/Components/LoadingView.swift` | Shared `.loading` state |
| `NoteMind/Core/DesignSystem/Components/ErrorView.swift` | Shared `.error` state with retry |
| `NoteMind/Core/DesignSystem/Components/EmptyStateView.swift` | Shared `.empty` state with CTA |
| `NoteMind/Core/DesignSystem/Components/PlaceholderScreen.swift` | Scaffolding for unbuilt screens |
| `NoteMind/Domain/Model/AppAppearance.swift` | Appearance preference, free of SwiftUI |
| `NoteMind/Feature/NotesList/NotesListView.swift` | Notes tab root (placeholder) |
| `NoteMind/Feature/Tasks/TasksView.swift` | Tasks tab root (placeholder) |
| `NoteMind/Feature/Settings/SettingsView.swift` | Settings tab root; appearance is live |
| `NoteMindTests/Core/RouterTests.swift` | Push / pop / popToRoot / sheet behaviour |
| `NoteMindTests/Core/SettingsStoreTests.swift` | Defaults, persistence, bad-data fallback |
| `NoteMindTests/Core/StringTextTests.swift` | Blank detection and snippet clipping |

## Important Types Added

| Type | Kind | Responsibility | Why it lives there |
|---|---|---|---|
| `AppEnvironment` | `@MainActor @Observable final class` | Builds and holds every dependency | `DI/` — the composition root belongs outside any feature |
| `Router` | `@MainActor @Observable final class` | Owns one navigation path | `Core/Navigation/` — shared by all features, owned by none |
| `Route` / `SheetRoute` | `enum, Hashable, Sendable` | Names every destination | `Core/Navigation/` — features refer to routes, not to each other's views |
| `AppTab` | `enum, CaseIterable, Sendable` | The three tab roots and their SF Symbols | `Core/Navigation/` — describes app structure |
| `SettingsStore` | `@MainActor @Observable final class` | Reads/writes preferences | `Core/Storage/` — infrastructure, injectable defaults for tests |
| `AppAppearance` | `enum, Sendable` | The appearance preference itself | `Domain/Model/` — a domain concept; deliberately has no SwiftUI import |
| `AppError` | `enum: LocalizedError, Sendable` | One error type for the UI | `Core/Common/` — every layer maps into it |
| `AppClock` / `SystemClock` | `protocol` / `struct` | Injectable "now" | `Core/Common/` — lets tests pin timestamps |
| `Theme` | caseless `enum` | Design tokens | `Core/DesignSystem/` — a namespace, not an instantiable type |
| `NMButton` … `EmptyStateView` | `struct: View` | Reusable UI primitives | `Core/DesignSystem/Components/` — no feature owns them |

## Folder Structure Changes

New this phase: `App/`, `Core/Common/`, `Core/Common/Extensions/`, `Core/DesignSystem/`,
`Core/DesignSystem/Components/`, `Core/Navigation/`, `Core/Storage/`, `Domain/Model/`,
`DI/`, `Feature/NotesList/`, `Feature/Tasks/`, `Feature/Settings/`, `NoteMindTests/Core/`
and `docs/`.

Still to come: `Core/AI/` and `Core/Persistence/` (Phases 2–3), `Domain/Repository/`,
`Domain/UseCase/`, `Data/Mapper/`, `Data/Repository/` (Phase 2), `Feature/NoteEditor/`,
`Feature/NoteDetail/` (Phase 2) and `Feature/AskNote/` (Phase 4).

The Xcode project uses a **file-system synchronized group**, so these folders appear in
Xcode and compile as soon as they exist on disk — no `project.pbxproj` edit per file.

## Interview Notes

**Why `@Observable` over `ObservableObject`?**
Property-level change tracking. `ObservableObject` fires one `objectWillChange` for the
whole object, so every observing view redraws on any change. `@Observable` records which
properties a view read during `body` and invalidates only those views. It also drops the
`@Published` boilerplate and works with plain `let`/`var`.

**How is dependency injection done without a framework?**
Constructor injection into a single composition root (`AppEnvironment`), created once in the
`App` and passed down through SwiftUI's environment. Dependencies are protocols
(`AppClock` today; `NoteRepository`, `AIService` later), so tests substitute fakes by
constructing a different `AppEnvironment`. No singletons, no global mutable state.

**What makes this navigation "type-safe"?**
The stack path is `[Route]`, a compile-checked enum, rather than `[AnyHashable]` or a stack
of untyped destinations. Adding a case forces you to handle it in the one
`navigationDestination`. Because routes carry IDs and not model objects, they stay valid
after a reload and can be persisted or deep-linked into.

**Why does each tab get its own `Router`?**
So tab histories are independent — that's the platform-expected behaviour. Switching to
Tasks and back should return you to where you were in Notes, not reset it.

**What does `SWIFT_STRICT_CONCURRENCY = complete` actually buy you?**
The compiler checks every crossing of an isolation boundary. Passing a non-`Sendable` value
between actors, or touching main-actor state from a background task, becomes a build error
instead of an intermittent crash. It's what makes the streaming work in Phase 4 safe to
write.

**Why does `AppAppearance` live in `Domain/` while its `ColorScheme` mapping lives in
`DesignSystem/`?**
The preference is a domain concept and shouldn't force `import SwiftUI` on the domain layer.
The mapping to a SwiftUI type is a presentation concern, so it lives in an extension in the
design system. That keeps the domain portable — to tests, to a widget, to a watch target.

**Why is `AppClock` a protocol rather than just calling `Date()`?**
Anything that stamps `createdAt`/`updatedAt` becomes untestable when it reads the wall
clock. With an injected clock, a test pins "now" and asserts on exact timestamps.

**How do you keep a design system honest?**
Semantic tokens, one component per role, and system colours as the base. `Theme.Spacing.md`
instead of `12` means a spacing change is one edit. Building `NMButton` once means the AI
actions can't drift visually from the destructive ones.

## Learning Checklist

- ✅ `@Observable` classes and property-level observation
- ✅ Observation-based environment injection (`.environment` / `@Environment(Type.self)`)
- ✅ `@Bindable` for bindings into an object you don't own
- ✅ `@MainActor` isolation and `Sendable` value types under Swift 6
- ✅ `NavigationStack(path:)` with a type-safe `Route` enum
- ✅ Protocol-based DI with a single composition root
- ✅ Design tokens, Dynamic Type and automatic light/dark support
- ✅ Swift Testing: `@Test`, `#expect`, suites, `@MainActor` suites
- ✅ Adding a unit-test target and a shared scheme by hand
- □ SwiftData `@Model`, `ModelContainer`, `@Query` *(Phase 2)*
- □ Repository + use-case layering over a real store *(Phase 2)*
- □ Apple NaturalLanguage for on-device text analysis *(Phase 3)*
- □ `AsyncStream` and structured-concurrency cancellation *(Phase 4)*

## Future Improvements

- **`PlaceholderScreen` is scaffolding.** It exists so the shell is navigable before the
  real screens are written, and every use of it disappears by Phase 5.
- **`AppEnvironment` will grow.** Once repositories and use cases arrive, a flat list of
  properties may be worth grouping (e.g. a nested `UseCases` bag) to keep it readable.
- **Settings is partial by design.** Streaming speed, summary length and "clear AI history"
  need the AI engine to exist first, so they land in Phase 5 alongside the rest of the
  settings screen.
- **No `LICENSE`, `CONTRIBUTING.md`, issue templates or CI yet.** Phase 6 adds the full
  open-source file set and the GitHub Actions workflow; the shared scheme added here is
  what that workflow will build against.
- **Accessibility beyond the basics.** Dynamic Type and labels are in place; a VoiceOver
  pass over the real screens belongs with those screens.
