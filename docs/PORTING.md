# Porting narration from Lumen_exemple, and the voice API

Only what matters when working on the code.

## What we take

Lumen_exemple is written in Swift and Lumen in Flutter, so the code is **rewritten** in Dart, not copied. Tests move together with the logic. The port is finished; the table shows where things came from.

| In Lumen_exemple (Swift) | What it is | In Lumen (Dart) |
|---|---|---|
| `LumenReader/SpeechText.swift` | Splits a chapter into phrases; the Lumen voice reads paragraphs with a ramp-up (one sentence first, then growing parts) | Narration core, stage 1 |
| `LumenReader/SpeechTiming.swift`, `SpeechAlignment.swift` | Word timing from loudness, highlighting the sentence under the voice | Narration core, stage 1 |
| `LumenReader/LumenVoice.swift` | Server client: address and key, `/v1/voices`, `/v1/speak`, cache key | Narration core, stage 1 |
| `LumenReader/NeuralVoice.swift` (`NeuralVoiceCache`) | Phrase cache on the device | Narration core, stage 1 |
| `LumenReader/NeuralVoicePlayer.swift`, `LumenUI/Reader/ReadAloud.swift` | Player, waiting when the connection drops, fallback voice | Player, stages 3–4 (rewritten more simply, without the reader and the notes database) |
| `App/` icon | App icon | Stage 0 |

ElevenLabs is not ported unless Brad asks for it.

## Voice server

Repository [lumen-voice-server](https://github.com/BradD06/lumen-voice-server): Fish Audio Drama 3 or Qwen3-TTS 1.7B (fine-tuned for Russian stress). It runs at home (`6-server.bat`, https through Tailscale) or on a rented GPU behind a Cloudflare gateway.

- `GET /v1/voices` → `{"voices": [{"id": "a", "name": "…"}]}`
- `POST /v1/speak` `{"text": "…", "voice": "a", "language": "ru"}` → `audio/mpeg`
- `GET /v1/voices` also returns `"custom": true` for a voice made in the app and `"removable": true` if it can be removed (new server: any voice but the last one); `DELETE /v1/voices/<id>` removes a voice, its file goes to `voices/removed`
- Voice from a description: `GET /v1/voices/design` → `{"available", "reason", "job"}`; `POST /v1/voices/design` `{"description", "attempt"}` → 202 `{"job", "state", "step", "variants"}`; `GET /v1/voices/design/<job>` is the state (`queued`, `working`, `ready`, `failed`); `GET …/<job>/<1-3>` is the wav of a variant; `POST …/<job>/<1-3>` `{"name"}` → `{"voice": {"id", "name"}}`. An older server answers 404 and the app asks to update it
- Book characters (one narrator plays them differently; switched off in the app): `GET /v1/books/<book>/cast?voice=<narrator>` → `{"book", "state", "step", "progress", "version", "enabled", "characters": [{"id", "name", "kind", "gender", "age", "look", "voice", "quote", "lines", "voiced"}]}` (`state`: `reading`, `voicing`, `ready`, `need_text` = send the text again, `failed`; 404 = the server has not seen this book); `POST /v1/books/<book>/cast` `{"title", "chapters": [{"text"}], "voice", "again"}` → 202; `voiced` means the narrator already plays the character; `/v1/speak` takes a `"book"` field. An older server answers 404 and lines are read as before
- Performance cues for a whole book: `POST /v1/marks` (`prepare_marks` on the server), called by `BookCues` when a book is first opened
- Scene moods for music: `/v1/moods` on the gateway only (`cloudflare/moods.js`)
- Chapters in advance: `POST /v1/orders` `{"ref", "book", "title", "author", "voice", "language", "chapters": [{"index", "title", "parts": [{"key", "text"}]}]}` → 201 `{"id", "state", "total", "done", "left", "ready": [keys], "bad": [keys], "error"}`; `state`: `queued`, `working`, `paused`, `failed`, `ready`, `delivered`, `cancelled`; `key` is the phrase's name in the app cache, `ref` is the request number (repeating it does not create a second order). `GET /v1/orders/<id>` is the state, `GET …/audio/<key>` the audio, `POST …/have` `{"keys"}` means collected, so the server deletes them, `DELETE /v1/orders/<id>` cancels. An old server and the shared one answer 404, and the app narrates by itself
- Catalog of ready-narrated books: `GET /v1/catalog` (genres, book of the week, access, purchased), `/v1/catalog/<id>` (details and chapters), `/v1/catalog/<id>/cover`, `/v1/catalog/<id>/audio/<chapter>/<part>`; details are in `docs/CATALOG.md` in the server repository
- `GET /health`
- Key: a link from the server window, `https://…/#key=…`. The key is kept only in the system's secure storage, never in settings or in the repository.
- The first phrase can take long (the server warms up): the timeout is 120 s.

## Pitfalls that must not come back

1. **Silence in the background.** While the voice waits for the next phrase, iOS and Android put the app to sleep. It needs the background audio mode and something playing (silence) during the pause.
2. **Lock screen.** The system calls the lock-screen button and artwork handlers off the main thread; on iOS this crashed the app.
3. **Late downloads.** After a jump to another phrase, old server answers must be dropped (a jump counter).
4. **Never cancel a paid download that has started**; always finish writing it to the cache.
5. **Word timing** is not provided by the server: it is computed from loudness, 0.12 s ahead, otherwise the highlight lags.
6. **Places in the text** are counted the same way everywhere (UTF-16, as in Dart strings). Footnotes are replaced with spaces of the same length, not deleted.
7. **Line breaks in EPUB** break sentence splitting: replace them with spaces first.
8. **Syncing the place:** don't write "almost the same place" with a fresh time, or one device overwrites another.
9. **Slow server:** three next parts are prepared in parallel.
10. **Changing the voice** means narrating the same phrase again (the cache key includes the voice), from the next phrase, without stopping.
11. **A book language** the voice doesn't know (not ru, en, de, fr, es, it, pt, zh, ja, ko, uk, pl) is read by the system voice.
12. After a server update the voices may change: settings need a "Clear cache" button.
