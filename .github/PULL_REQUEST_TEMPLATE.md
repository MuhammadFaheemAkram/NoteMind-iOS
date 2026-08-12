## What

<!-- What does this change do? One or two sentences. -->

## Why

<!-- What problem does it solve? Link the issue if there is one: Closes #123 -->

## How it was verified

<!-- Tests added, and what you actually did in the simulator. "Tests pass" alone is not
     verification for a UI change — a view model test cannot catch a view that forgets to
     call start(). -->

- [ ] `xcodebuild test -scheme NoteMind -destination 'platform=iOS Simulator,name=iPhone 17'` passes
- [ ] Ran the affected screens in the simulator

## Screenshots

<!-- Required for any UI change. Before/after if you're changing something that exists.
     docs/SCREENSHOTS.md explains how to regenerate the documented set. -->

## Checklist

- [ ] Views hold no business logic; view models expose read-only state
- [ ] No `@Query` in a view; storage stays behind the repository protocols
- [ ] `@Model` types don't escape the data layer
- [ ] New async surfaces model loading / empty / loaded / error explicitly
- [ ] Any new wait in a test is bounded (`waitUntil`), not an open-ended `await`
- [ ] Comments explain *why*, not *what*
- [ ] Docs updated if behaviour or architecture changed
