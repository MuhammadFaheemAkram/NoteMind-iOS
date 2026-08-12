# Changelog

All notable changes to this project are documented here.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this
project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.0.0] — 2026-08-12

First complete release. Built in six phases, each documented in `docs/PHASE_N_SUMMARY.md`.

### Added

**Notes**
- Create, edit and delete notes with a title, a body and tags.
- Search across titles, bodies and tag names, with a tag filter row and a live result count.
- Swipe-to-delete, and distinct empty states for an empty library versus filtered-out results.

**On-device assistant**
- **Summarize** — extractive summarization over the note's own sentences, ranked by
  term-frequency salience using Apple's `NaturalLanguage` for sentence segmentation,
  part-of-speech tagging and lemmatisation. Length is configurable.
- **Extract Tasks** — action items detected from checkbox lines, marker words (`TODO:`,
  "need to", …) and imperative-mood sentences. Re-running reconciles rather than replaces,
  so completed items keep their state.
- **Ask** — grounded question answering over a single note. The question is reduced to its
  content terms, sentences are scored by IDF-weighted overlap, and the best ones are
  returned verbatim. When nothing matches, it says so rather than guessing.
- Answers stream in chunk by chunk with a Stop button that genuinely cancels the work.
- Per-note conversation history, persisted; a stopped answer keeps whatever arrived.

**Tasks**
- Every generated task across the library, grouped by source note, with per-group progress,
  tap-to-toggle, swipe-to-delete, and a header that opens the note.

**Tags**
- Rename, recolour and delete tags, with per-tag usage counts. Renaming onto an existing
  name is rejected rather than silently merging. Deleting detaches the label and keeps the
  notes.

**Settings**
- Appearance (System / Light / Dark), summary length, typing speed, and Clear AI history.

### Technical

- Swift 6 language mode with `SWIFT_STRICT_CONCURRENCY = complete`; iOS 17 minimum.
- SwiftUI throughout, with the Observation framework for state.
- SwiftData for persistence, behind repository protocols — no `@Query` in any view. Changes
  are published as `AsyncStream`s, so the UI stays reactive without depending on the store.
- Protocol-based dependency injection through a single composition root (`AppEnvironment`).
- The assistant sits behind an `AIService` protocol and runs off the main actor; swapping it
  for a networked implementation is one line in `AppEnvironment`.
- 195 tests (Swift Testing) covering the AI engine as pure functions, both repositories
  against in-memory containers, and all six view models — including streaming, cancellation
  and partial-answer persistence.
- GitHub Actions CI building and testing on an iOS simulator.
- Zero third-party dependencies; no network code anywhere in the app.

### Notable fixes made during development

- A `ModelContext` does not retain its `ModelContainer`; holding only the context left it
  dangling and crashed inside SwiftData. Recorded in `docs/PHASE_2_SUMMARY.md`.
- `localizedStandardCompare` applies forced ordering, so it never reports two strings equal
  across a case difference — duplicate-tag detection built on it silently created "Work" and
  "work" as separate tags.
- Question answering matched on lemmas alone and missed words that parse as a different part
  of speech in a question than in a note ("marketing" as noun vs verb). It now indexes both
  the lemma and the surface form.
- The chat bubble claimed "Grounded in this note" under the engine's own not-found message.

[1.0.0]: https://github.com/BitFuse/NoteMind/releases/tag/v1.0.0
