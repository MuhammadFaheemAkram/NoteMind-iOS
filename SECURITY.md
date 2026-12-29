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

NoteMind has two kinds of builds:

- **Without a server address** (a fresh clone): the app makes no requests and has no accounts.
- **With a server address** (`Config/Local.xcconfig`, never committed): the app has a login and
  can use the real AI. The rest of this section is about this build.

**What leaves the device, and when**

| What | When | Where to |
|---|---|---|
| Name, email, password, invitation code | At sign up and log in | The NoteMind server |
| The text of one note, and the question | Only when *Real AI* is chosen in Settings and the user taps Summarize, Extract Tasks or Ask | The NoteMind server, and from there Google Gemini |

- The engine on the device is the default, so nothing of a note is sent before the user chooses
  the real AI. Settings and the Ask screen say where the text goes.
- The server runs on the free plan of Gemini for now, and Google may use what is sent to improve
  its products. The app says so and asks for made-up notes only.
- Notes, summaries, tasks and conversations are saved only on the device. There are no analytics
  and no third-party SDKs.

**How the login is protected**

- The tokens are in the **Keychain**, readable only after the first unlock and only on this
  device, so a backup on another device doesn't have them. Name and email are in `UserDefaults`.
- iOS keeps the Keychain when an app is removed. After a new installation the old tokens are
  thrown away.
- The refresh token works once. All requests share one refresh, and a refresh that the server
  refuses ends the login. A log out removes the tokens from the device; the access token still
  works for up to 60 minutes if somebody copied it.
- A release build only talks `https`, with the certificate checks of iOS. Only a debug build may
  use plain `http`, for a server on your own computer.
- **No secrets in the app.** The key of the AI is on the server. The address of the server is in
  the bundle and is not a secret. `docs/AI_ENGINE.md` says why a key must never ship in a client.
- The app writes no text of a note, no password and no token to the log.

What else is in scope:

- **Local data at rest.** Notes, tags, AI summaries, extracted tasks and conversations live
  in a SwiftData store inside the app container, protected by the device's own file
  protection and passcode. NoteMind adds no encryption of its own — anyone with an unlocked
  device or a backup of it can read the notes.
- **Untrusted text.** Notes and the answers of the real AI are shown as plain `Text`. There is
  no HTML, no `WebView` and no templating, so they have no path to execution. The engine on the
  device only selects sentences from the note; the real AI writes its own and can be wrong.
- **Debug-only demo seeding.** `-seedDemoLibrary` swaps in a throwaway in-memory store for
  regenerating documentation screenshots. Its implementation is `#if DEBUG` throughout and
  is not present in a release build.

If a change sends something new, or adds a third-party dependency, this document needs to
change with it.
