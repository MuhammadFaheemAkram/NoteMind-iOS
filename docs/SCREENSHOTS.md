# Screenshots

Captured on an iPhone 17 simulator (iOS 26) from a real build — not mockups. Every screen
below comes from the same seeded library, so the content is consistent across shots.

## Notes

| Notes list | Note editor |
|---|---|
| ![Notes list](screenshots/01-notes-list.png) | ![Note editor](screenshots/08-note-editor.png) |

The list shows the tag filter row, coloured tag chips, snippets and relative timestamps.
The editor has a title field, tag toggling with inline creation, and a `TextEditor` body.

## The assistant

| Summary | Extracted action items |
|---|---|
| ![Note detail with summary](screenshots/02-note-detail.png) | ![Note detail with tasks](screenshots/03-note-detail-tasks.png) |

Summarize returns the note's own sentences, ranked by how much of its vocabulary they
carry. Extract Tasks picks up the `TODO:` line, the imperative sentence and the checkbox
item, and ignores "The team met on Friday to agree the date."

### Ask

![Ask this note](screenshots/04-ask-note.png)

Both answers are sentences lifted verbatim from the note, marked *Grounded in this note ·
on-device*. Ask a question the note doesn't cover and it says so instead — and the
attribution is withheld, because that message is the engine's wording, not the note's.

## Tasks, tags and settings

| Tasks | Tags | Settings |
|---|---|---|
| ![Tasks](screenshots/05-tasks.png) | ![Tags](screenshots/07-tags.png) | ![Settings](screenshots/06-settings.png) |

Tasks are grouped by source note with per-group progress; the header opens the note. Tags
show how many notes use each. Settings covers appearance, summary length, typing speed and
clearing AI history.

## Dark mode

![Notes list in dark mode](screenshots/09-notes-list-dark.png)

The palette is built from system colours, so light mode, dark mode and increased contrast
all work without a second set of assets.

---

## Regenerating these

The screenshots are a build artifact, not a hand-assembled gallery. The app ships a
DEBUG-only launch argument that boots it on a throwaway in-memory store containing exactly
the library shown above — the notes, tags, summary, tasks and conversation are all seeded by
`NoteMind/App/DemoLibrary.swift`, with scripted timestamps so the list shows a believable
spread of ages rather than four notes all saying "now".

```bash
UDID=$(xcrun simctl list devices available | grep -m1 "iPhone 17 (" | grep -oE "[0-9A-F-]{36}")
xcrun simctl boot "$UDID"

xcodebuild build -scheme NoteMind -destination "id=$UDID"
APP=$(xcodebuild -scheme NoteMind -destination "id=$UDID" -showBuildSettings \
      | awk -F' = ' '/ BUILT_PRODUCTS_DIR/ {print $2}' | head -1)/NoteMind.app

xcrun simctl uninstall "$UDID" BitFuse.NoteMind
xcrun simctl install "$UDID" "$APP"
xcrun simctl launch "$UDID" BitFuse.NoteMind -seedDemoLibrary
```

Then navigate to each screen and capture it:

```bash
xcrun simctl io "$UDID" screenshot docs/screenshots/01-notes-list.png
```

Images are downscaled to 720px wide before committing, which keeps them sharp at documentation
sizes without adding megabytes to every clone:

```bash
sips --resampleWidth 720 docs/screenshots/*.png
```

`DemoLibrary` is `#if DEBUG` throughout and compiles out of release builds. It uses its own
in-memory container and its own `UserDefaults` suite, so running it never touches real notes
or settings.
