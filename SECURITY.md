# Security Policy

## Supported versions

| Version | Supported |
|---|---|
| 1.0.x | ✅ |

## Reporting a vulnerability

Please report security issues privately rather than opening a public issue.

Use GitHub's **[Report a vulnerability](https://docs.github.com/en/code-security/security-advisories/guidance-on-reporting-and-writing/privately-reporting-a-security-vulnerability)**
flow on this repository, or contact the maintainers directly. Include the steps to
reproduce, the impact you believe it has, and the version or commit you tested.

You can expect an acknowledgement within a few days and an assessment shortly after. Please
give us a reasonable window to ship a fix before disclosing publicly.

## Threat model

NoteMind is deliberately narrow, and most of the usual mobile attack surface simply does not
exist here:

- **No network layer.** The app makes no requests. There is no client, no endpoint and no
  certificate handling anywhere in the codebase.
- **No accounts, no authentication, no analytics, no third-party SDKs.** Nothing is
  transmitted, because there is nothing to transmit it to.
- **No secrets.** The assistant runs on-device on Apple's `NaturalLanguage` framework. There
  is no API key in the bundle, the `Info.plist`, an `.xcconfig`, or the asset catalogue —
  see `docs/AI_ENGINE.md` for why a key must never ship in a client, and what a real
  backend integration would have to look like instead.

What remains in scope:

- **Local data at rest.** Notes, tags, AI summaries, extracted tasks and conversations live
  in a SwiftData store inside the app container, protected by the device's own file
  protection and passcode. NoteMind adds no encryption of its own — anyone with an unlocked
  device or a backup of it can read the notes.
- **Untrusted note content.** Note text is user-authored and rendered as plain `Text`, and
  the AI engine only ever selects sentences from it. There is no HTML, no `WebView` and no
  templating, so note content has no path to execution.
- **Debug-only demo seeding.** `-seedDemoLibrary` swaps in a throwaway in-memory store for
  regenerating documentation screenshots. Its implementation is `#if DEBUG` throughout and
  is not present in a release build.

If a future change introduces a network call, an account, or a third-party dependency, this
document needs to change with it.
