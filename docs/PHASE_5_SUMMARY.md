# Phase 5 — Tasks, Tags, Search and Settings

## Phase Goal

Phases 2–4 built features one screen at a time: notes on the Notes tab, AI output on the
note that produced it, conversations inside a sheet. This phase makes the app *whole* — it
adds the views that cut across notes rather than living inside one.

The recurring problem is **joining two independent streams**. A task knows its `noteID` but
not its note's title; a tag knows its name but not how many notes use it. Neither the store
nor the domain model should carry the join — a task doesn't own a note, and denormalising
the title onto the task would make it stale the moment the note is renamed. So the join
happens in the view model, over two live streams, and that turns out to have a subtlety
worth getting right: **both streams have to have delivered before you can publish anything
truthful.** Publishing early is how you get a task list with no group headers, or every tag
reading "Not used yet".

The rest is completion: tag management, search that also matches tag names, and the
Settings screen the last two phases kept deferring preferences into.

## What Was Implemented

**Tasks screen**
- `TasksViewModel` joins the task and note streams into `[TaskGroup]`, one group per note,
  ordered newest-updated first — the same order the notes list uses.
- Per-group progress ("1 of 3 done"), tap-to-toggle, swipe-to-delete, and a group header
  that pushes through to the source note.
- Explicit loading / empty / loaded / error states.

**Tag management**
- `NoteRepository.updateTag(id:name:colorHex:)` and `deleteTag(id:)`. Renaming onto another
  tag's name is rejected rather than silently merged; deleting nullifies the relationship,
  so notes keep their content and simply lose the label.
- `TagManagerViewModel` pairs each tag with its usage count from the note stream.
- `TagManagerView` — a list with usage counts, swipe-to-delete behind a confirmation that
  names how many notes are affected, and an edit sheet for renaming and recolouring with a
  live chip preview.
- Reached from Settings via a new `Route.tagManager`.

**Search polish**
- `SearchNotesUseCase` now matches tag names as well as title and body.
- The notes list shows a result count with an inline Clear while filters are active.

**Settings**
- Summary length and typing speed pickers, wired to the preferences Phases 3 and 4 added.
- Clear AI history behind a confirmation, with a completion alert.
- A Tags row into the manager, and honest copy about what the assistant is.

**Tests** — the suite grows from 165 to **195**.

## iOS / Swift Concepts Demonstrated

**Joining independent async streams.** Both `TasksViewModel` and `TagManagerViewModel`
consume two `AsyncStream`s and recompute a derived value when either fires. The pattern is
one `for await` as the outer loop and a child `Task` for the second stream, torn down by a
`defer` — the same shape Phase 2 established, now with a real join on top.

**Guarding derived state until every input has arrived.** Both view models keep `hasX` /
`hasY` flags and refuse to publish until both are set. This is not defensive
over-engineering: the tag manager was written without the guard, and a test caught it
showing "Not used yet" for a tag that had a note. The streams deliver independently, so
"first emission" is not "ready".

**Deriving instead of denormalising.** A task's group header is its note's *current* title,
computed at display time. Storing the title on the task would have been fewer moving parts
and permanently wrong after the first rename.

**UI models with a purpose.** `TaskGroup` and `TagUsage` exist only to shape data for one
screen, so they live beside their view models rather than in `Domain/Model/`. Conventions
§3.4 allows a UI model "only when needed" — the test is whether it carries information the
domain genuinely doesn't have, which a join does.

**Nullify versus cascade.** AI output cascades with its note because it's meaningless
without it. A tag nullifies, because a note without a label is still a note. Choosing per
relationship rather than picking one rule is the whole point of having both.

**Rejecting rather than merging.** Renaming a tag onto an existing name could merge the two.
It throws instead — merging is a destructive operation the user didn't ask for, and it would
silently change which notes carry which label.

**`.sheet(item:)` with an `Identifiable` model.** The tag editor is presented from an
optional `Tag`, so the sheet's identity and its content come from one value and the editor
never renders without a subject.

## Data Flow

```
Tasks tab
   observeTasks(noteID: nil) ─┐
                              ├─▶ TasksViewModel.rebuild()   (only once both have fired)
   observeNotes()            ─┘        group tasks by noteID
                                       walk notes in order → [TaskGroup]
                                  → state = .loaded / .empty

   toggle → ToggleTaskUseCase → AIRepository → SwiftData
          → broadcaster.storeDidChange() → both streams re-emit → rebuild

Settings → Tags
   observeTags() ─┐
                  ├─▶ TagManagerViewModel.rebuild() → [TagUsage]
   observeNotes()─┘        count notes carrying each tag

   rename → UpdateTagUseCase → NoteRepository (rejects duplicate names)
          → broadcaster → tag *and* note streams re-emit
          → every note card showing that chip updates too
```

## Important Files Added

| File | Purpose |
|---|---|
| `NoteMind/Feature/Tasks/TasksViewModel.swift` | Joins tasks and notes into `[TaskGroup]` |
| `NoteMind/Feature/Tags/TagManagerViewModel.swift` | Pairs tags with usage counts; edits and deletes |
| `NoteMind/Feature/Tags/TagManagerView.swift` | Tag list plus the rename/recolour sheet |
| `NoteMindTests/Feature/TasksViewModelTests.swift` | Grouping, ordering, progress, toggle, delete |
| `NoteMindTests/Feature/TagManagerViewModelTests.swift` | Counts, rename, duplicate rejection, delete |

Files changed: `NoteRepository` + `SwiftDataNoteRepository` (`updateTag`, `deleteTag`),
`TagUseCases` (`UpdateTagUseCase`, `DeleteTagUseCase`), `SearchNotesUseCase` (tag-name
matching), `Route` (`.tagManager`), `RootView` (tag route, real Tasks view model),
`TasksView` (the whole screen), `SettingsView` (the whole screen), `NotesListView` (result
count), `AppEnvironment` (two use cases), and the search / settings / repository test suites.

## Important Types Added

| Type | Kind | Responsibility | Why it lives there |
|---|---|---|---|
| `TaskGroup` | `struct, Identifiable` | One note's tasks plus its progress | `Feature/Tasks/` — a UI model, not a domain concept |
| `TagUsage` | `struct, Identifiable` | A tag plus how many notes use it | `Feature/Tags/` — same reasoning |
| `TasksState` | `enum, Equatable` | Explicit screen states | Beside its view model |
| `TasksViewModel` | `@MainActor @Observable` | Joins two streams; toggles and deletes | `Feature/Tasks/` |
| `TagManagerViewModel` | `@MainActor @Observable` | Tag list, rename, delete | `Feature/Tags/` |
| `UpdateTagUseCase` / `DeleteTagUseCase` | `@MainActor struct` | Tag editing intents | `Domain/UseCase/` |

## Folder Structure Changes

New: `NoteMind/Feature/Tags/`. Every folder the project planned in Phase 1 now exists and
holds real code, and the last placeholder screen is gone.

## Interview Notes

**Why join tasks to notes in the view model rather than storing the note title on the task?**
Because the title changes. Denormalising it means every rename leaves stale headers behind
and needs a migration pass to fix. The join costs a dictionary lookup per render and is
always correct. Storage denormalisation buys speed you don't need at this scale.

**What was the bug with the two streams?**
`TagManagerViewModel` computed usage counts as soon as the *tag* stream fired, which is
before the *note* stream has delivered — so every tag briefly showed "Not used yet". The fix
is a flag per stream and a guard in `rebuild()`. It's a general hazard of joining
independent async sources: the first emission of one input is not the same as being ready.

**How do you test something that only shows up as a one-frame flicker?**
You don't test the frame; you test the invariant. The test asserts the count is correct, and
the un-guarded version failed it because the wait condition (`tags.count == 1`) was satisfied
by the tag stream alone. That's also the lesson about writing the wait: wait on the value you
are asserting, not a proxy for it.

**Why does deleting a tag nullify while deleting a note cascades?**
Because of what the data means. A summary or a task has no existence apart from its note, so
it cascades. A note has plenty of existence apart from a label, so removing the tag just
detaches it. Delete rules are a modelling decision, not a default to apply uniformly.

**Why reject a rename that collides instead of merging the tags?**
Merging silently changes which notes carry which label, and there's no undo. The user asked
to rename one tag, not to combine two. Rejecting with a clear message keeps the destructive
option in the user's hands.

**Why does search match tag names?**
Because a tag is part of how a user describes a note. Typing "work" and getting nothing back
when there's a Work tag on four notes is a failure of the search box, not of the user's
mental model. It's three lines in a pure function, and it's covered by two tests.

**Both new screens deferred their settings until now — was that the right call?**
Yes, and the sequencing was deliberate. `SummaryLength` and `StreamingSpeed` were added to
`SettingsStore` in the phases that *needed* them, because the engine can't run without a
point budget or a pace. Their pickers waited until there was a Settings screen worth putting
them in. The alternative — a settings screen built before anything had preferences — would
have been scaffolding.

## Learning Checklist

- ✅ Joining two independent `AsyncStream`s in a view model
- ✅ Readiness guards before publishing derived state
- ✅ Deriving display data instead of denormalising storage
- ✅ UI models scoped to a feature, and when they're justified
- ✅ Nullify versus cascade delete rules, chosen per relationship
- ✅ Rejecting destructive-by-implication operations rather than guessing
- ✅ `List` sections with interactive headers
- ✅ `.sheet(item:)` driven by an optional `Identifiable`
- ✅ Writing async test waits against the asserted value, not a proxy
- □ CI, the full open-source file set, and final documentation *(Phase 6)*

## Future Improvements

- **The Tasks screen has no filter.** Completed items stay in place. "Hide completed" and
  sorting by note versus by age are the obvious next controls; the group header already
  carries the progress that would drive them.
- **Tasks can't be reordered or edited.** They're generated, so editing them raises the
  question of what a re-run should do with an edited item — worth answering before building.
- **No tag creation from the manager.** Tags are still only born inside the editor, which is
  where they're needed; adding a "+" here would be tidy but nothing currently wants it.
- **No merge for tags.** Rejecting a colliding rename is safe but leaves the user to move
  notes across by hand. A deliberate merge action, clearly labelled, would be better than
  making rename do it implicitly.
- **Search is still in-memory and un-debounced.** Correct at this scale and documented as
  such since Phase 2; the swap point is a predicate-backed repository query.
- **`TaskGroup` recomputes on every emission.** Fine for a note library; if it ever isn't,
  the fix is caching keyed on the two arrays' identities, not a different architecture.
