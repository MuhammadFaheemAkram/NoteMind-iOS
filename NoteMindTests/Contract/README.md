# The contract

What the NoteMind API promises to the Android, iOS and Flutter apps. Every answer here was recorded from the real app, with a pretend AI. The notes in it are made up. How to use the API is in [the guide](../docs/API_GUIDE.md).

## The rules

- **In the apps:** copy this folder into the test resources, and play the answers from a local test server. Never edit a copy to make a test pass.
- **In this repo:** `tests/test_contract.py` fails when the API gives something else. After a change that was meant, run `RECORD=1 pytest tests/test_contract.py` and look at the difference.
- **Something new is fine:** a field, an event or an error code. So an app ignores what it doesn't know.
- **Removing, renaming or needing more is not:** apps that are already on a phone would break.
- **`code` is a promise, `detail` and `message` are not.** Their words can change at any time.

## Streams

Play these with status 200 and `Content-Type: text/event-stream; charset=utf-8`. Also cut them into small pieces at random places, in the middle of a line and of a letter such as `پ`, because a network does that too.

| File | Request | What it shows |
|---|---|---|
| `streams/summary.sse` | `POST /api/v1/ai/stream` with `requests/summary.json` | A normal answer. A piece can end inside a word, and `\n` starts a new line |
| `streams/ask_one_note.sse` | the same with `requests/ask_one_note.json` | A question about one note |
| `streams/no_action_items.sse` | the same with `requests/action_items.json` | Only `done`: there is nothing to do, and the app says so in its own words |
| `streams/ask.sse` | `POST /api/v1/ask` with `requests/ask.json` | The sources first, then the answer. Only `[1]` was used |
| `streams/ask_follow_up.sse` | the same with `requests/ask_follow_up.json` | A question that needs the one before it |
| `streams/ask_not_in_notes.sse` | the same with `requests/ask_not_in_notes.json` | The notes don't have the answer. There are sources, but no `[1]`, so show none |
| `streams/ask_not_saved.sse` | the same with `requests/ask.json` | `id` is null: hide the thumbs |

These go wrong. Keep the text and offer "Try again", but never save it as a finished answer:

| File | What it shows |
|---|---|
| `streams/error_half_way.sse` | The AI stopped after some text |
| `streams/error_busy.sse` | An error at once, without any text |
| `streams/error_bad_answer.sse` | The answer was cut off or blocked |
| `streams/error_internal.sse` | A mistake on our side |
| `streams/stops.sse` | The connection broke: no `done` and no `error` |
| `streams/stops_inside_an_event.sse` | The same, in the middle of an event. Drop the half event |

## Answers

These are the whole body, with status 200.

| File | Request |
|---|---|
| `answers/health.json` | `GET /health`, without a token |
| `answers/tasks.json` | `POST /api/v1/ai/tasks` with `requests/tasks.json` |
| `answers/no_tasks.json` | the same, when there is nothing to do |
| `answers/voice.json` | `POST /api/v1/voice` with a recording as the body |
| `answers/notes.json` | `GET /api/v1/notes`: all notes in the account. `transcript` is null for a note that was typed |
| `answers/spoken_note.json` | the same, after saving a note from `/voice` with `requests/save_spoken_note.json` |
| `answers/no_notes.json` | the same, in a new account |
| `answers/search.json` | `POST /api/v1/search` with `requests/search.json` |
| `answers/search_by_words.json` | the same, when the AI is not available |

`PUT /api/v1/notes/{local_id}` with `requests/save_note.json`, `DELETE /api/v1/notes/{local_id}` and `DELETE /api/v1/notes` answer 204 without a body. So does `POST /api/v1/ask/{id}/rating` with `requests/rating.json`.

### Accounts

The tokens in these files are not real ones. Sign up answers with 201, the others with 200.

| File | Request |
|---|---|
| `answers/register.json` | `POST /api/v1/auth/register` with `requests/register.json`, without a token |
| `answers/login.json` | `POST /api/v1/auth/login` with `requests/login.json`, without a token |
| `answers/refresh.json` | `POST /api/v1/auth/refresh` with `requests/refresh.json`, without a token |
| `answers/me.json` | `GET /api/v1/me` |
| `answers/ask_my_notes.json` | `PUT /api/v1/me/ask-my-notes` with `requests/ask_my_notes.json` |

`POST /api/v1/auth/logout` with `requests/refresh.json` and `POST /api/v1/me/delete` with the right password answer 204 without a body. `requests/delete_account.json` has the wrong one.

## Errors

Each file has the `status`, the `headers` that matter, and the `body`.

| File | When |
|---|---|
| `errors/401_UNAUTHORIZED.json` | The access token is missing, wrong or too old. From `/auth/login`: the email or the password is wrong. From `/auth/refresh`: the login has ended |
| `errors/404_NOT_FOUND.json` | Rating an answer that was deleted |
| `errors/409_TOO_MANY_NOTES.json` | Saving a new note in an account that is full |
| `errors/409_EMAIL_TAKEN.json` | Sign up with an email that has an account |
| `errors/413_RECORDING_TOO_LARGE.json` | A recording of more than 1,000,000 bytes |
| `errors/415_UNSUPPORTED_RECORDING.json` | The `Content-Type` is not a kind of recording that the server can read |
| `errors/422_NO_SPEECH.json` | Nobody speaks in the recording |
| `errors/422_WRONG_INVITE_CODE.json` | Sign up with a wrong or missing `invite_code`, with `requests/register_with_code.json` |
| `errors/422_WRONG_PASSWORD.json` | Deleting the account with a wrong password |
| `errors/422_VALIDATION_ERROR.json` | A field is missing, too long or wrong |
| `errors/429_DAILY_LIMIT_REACHED.json` | The AI has used up its money for today |
| `errors/429_TOO_MANY_REQUESTS.json` | Too many AI questions in one minute, or too many tries to log in |
| `errors/500_INTERNAL_ERROR.json` | A mistake on our side |
| `errors/502_AI_BAD_ANSWER.json` | Only for tasks and voice: the AI gave something we can't use |
| `errors/502_AI_BUSY.json` | Only for tasks and voice: Google has too many calls |
| `errors/502_AI_UNAVAILABLE.json` | Only for tasks and voice: the AI failed half-way |
| `errors/503_AI_UNAVAILABLE.json` | The server has no AI |
| `errors/503_UNAVAILABLE.json` | The server has no database |
