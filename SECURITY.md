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
| All notes: title, text and dates | At the login, and after that each new, changed or deleted note | The NoteMind server, which saves them in the account |
| The text of one note, and the question | Only when *Real AI* is chosen in Settings and the user taps Summarize, Extract Tasks or Ask | The NoteMind server, and from there Google Gemini |
| All notes, and the questions in the Ask tab | Only when *Ask all my notes* is on in Settings: once when it is switched on, then after every change | The NoteMind server, and from there Google Gemini |
| The recording of a voice note | Only when *Real AI* is chosen and the user records one and asks for the note | The NoteMind server, which doesn't keep it, and from there Google Gemini |
| The original words of a voice note | When the user saves the note | The NoteMind server, next to the note in the account |
| A thumb up or down | When the user taps it | The NoteMind server |

- **An account means that the notes are on the server.** The login screen says so. The notes are
  not encrypted end to end: who runs the server can read them.
- Google gets nothing before the user chooses the real AI, because the engine on the device is the
  default. *Ask all my notes* is a second switch, and off at first. The server keeps that choice
  and checks it. "On this device" switches it off too, and then the server deletes what it prepared
  for the search and the old questions.
- The server runs on the free plan of Gemini for now, and Google may use what is sent to improve
  its products. The app says so and asks for made-up notes only.
- **The microphone** is only used while the user records, and stops when the app is left. The
  recording is one file in the temporary folder of the app. It is deleted when the note is written,
  when the screen is left, and at the next launch if the app was closed in between.
- Tasks, tags, summaries and the conversations about one note are saved only on the device. There
  are no analytics and no third-party SDKs.
- **Another login on the same device** asks first, and then removes everything of the user before.
  Notes that were never saved in an account go to the account that logs in first.
- **Delete my account** in Settings asks for the password. It deletes the account with its notes on
  the server, and everything on the device.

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
