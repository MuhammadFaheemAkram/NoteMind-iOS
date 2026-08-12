---
name: Feature request
about: Suggest something NoteMind should do
title: ''
labels: enhancement
assignees: ''
---

## The problem

<!-- What are you trying to do that NoteMind makes hard or impossible? Describe the
     situation rather than the solution — it often turns out there's a better fix than the
     one that first comes to mind. -->

## What you'd like

<!-- Your proposed solution. -->

## Alternatives you've considered

<!-- Including "living with it". -->

## Does it fit the project?

NoteMind has two constraints that shape what belongs here:

- **It works entirely offline, on-device.** No network calls, no accounts, no third-party
  SDKs. A feature that needs a server is a different project — though
  `docs/AI_ENGINE.md` describes how a real backend would slot in behind the existing
  `AIService` protocol if someone wanted to build that.
- **The assistant never invents text.** It selects sentences the note already contains.
  Suggestions that require generating new prose can't be built on the current engine.

`docs/ROADMAP.md` lists what's already planned.

- [ ] This works offline and on-device
- [ ] This doesn't require the assistant to write text the user didn't
