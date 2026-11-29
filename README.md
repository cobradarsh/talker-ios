# Talker

A private conversation coach for iPhone (iOS 16+, built for TrollStore). It helps a shy person hold a good
conversation with someone they matched with on a dating app: an opener built on her profile, replies to what she
just wrote, a "screenplay" of where the chat can go (with what to say to each way she might answer), and an
endless supply of fresh threads.

- **With your own Anthropic API key**: Claude reads the chat (typed, pasted, or from screenshots), writes lines for
  her exact words in your voice, and looks things up on the web when that helps (a band, a show, a place for a
  date; never her as a person).
- **Without a key**: a built-in library (`App/Resources/library.json`): 14 topic decks with 78 scripted threads,
  games, openers by profile cue, rescues for sticky moments, and plans for moving from chat to meeting.

The writing rules live in `App/Core/Prompts.swift`: lines must be specific to her, easy to answer, true to what
"About you" says (nothing is invented; missing details become `[slots]`), and kind. It reads her interest honestly
and says so when the right move is to give space.

## Layout

| Path | What |
| --- | --- |
| `App/Core` | Foundation only: models, library + offline coach, prompts, answer reading, the API client |
| `App/*.swift`, `App/UI` | SwiftUI app: store, screenshots (Photos, Vision), screens |
| `tests/` | `run.sh` compiles `App/Core` with `CoreTests.swift` and runs it against `mock_api.py` |
| `tools/` | `phone.sh` (install and test hooks over SSH), `sim_test.sh` (simulator screenshots), `make_icon.py`, `lib_check.py` |

No Xcode project: `build.sh` compiles with `swiftc`, signs ad hoc with `App/app.entitlements` and zips the IPA.
CI (`.github/workflows/build.yml`) runs the tests and the build on every push.

## Test hooks

Off unless `Library/Caches/tk-diag` exists in the app's data container at launch. `talker://_diag/<command>`:
`state` (counts only), `demo` (invented sample data, shown but never saved), `tab?name=`, `open?index=`, `topic?key=`,
`scroll?to=`, `expand?on=`, `offline?task=`, `coach?task=` (demo data only), `snapshot?name=`, `keystate`,
`checkkey`, `dismiss`. None of them prints the user's own chats.

## Privacy

Everything is stored in the app's container on the phone. With a key saved, a request sends "About you", the notes
on her profile, the logged chat and any attached screenshots to Anthropic's API under that key, and nowhere else.
