# Lumen roadmap

Lumen narrates text books with a neural voice: clean, expressive and with intonation. It runs on Mac, iPhone/iPad, Windows and Android and is written in Flutter (Dart).

Each stage has its own GitHub issue. A stage is done when its PR is merged and its features are listed in [FEATURES.md](FEATURES.md).

## Decisions already made

- **Flutter / Dart**, one codebase for four systems (Nov 26, 2026).
- **One narrator for the whole book.** Characters differ only by intonation and have no voices of their own (Nov 26, 2026; confirmed Dec 23, 2026).
- **Background music** under the narrator is a required feature. Since Jan 1, 2027 it can follow the scenes.
- **"Glass" design** (Dec 26, 2026, on top of "Screen"): edged glass, bookmarks on books instead of progress bars, the accent color taken from the book cover.
- **"Screen" design** (Dec 24, 2026, replaced "Graphite"): large covers, dark and light styles, neutral colors. Details in [DESIGN.md](DESIGN.md).
- **A catalog of ready-narrated books and narration of your own books, side by side** (Dec 23, 2026).
- **The voice server is not always on.** The interface only says "server", never "PC". The app copes calmly with a sleeping server and no network.
- Only the icon and the narration mechanics come from Lumen_exemple; the Swift code is rewritten in Dart. What exactly, and the pitfalls, are in [PORTING.md](PORTING.md).
- The voice server lives in its own repository, [lumen-voice-server](https://github.com/BradD06/lumen-voice-server).

## Bottom menu (5 tabs)

Home · Catalog · Library · Add · Voices. Profile and settings are the round button in the top-left corner.

## Stages

| # | Stage | What the app gets | Status | Issue |
|---|---|---|---|---|
| 0 | Project foundation | An empty app with the icon and five tabs runs on all four systems; GitHub checks builds and tests | Done | [#1](https://github.com/BradD06/Lumen/issues/1) |
| 1 | Narration core in Dart | Text is split into phrases and paragraphs, the app talks to the voice server, phrases are cached, word timing is computed from the audio; all under tests | Done | [#2](https://github.com/BradD06/Lumen/issues/2) |
| 2 | Book import and storage | Add EPUB, FB2 or TXT; the book is split into chapters and paragraphs and saved | Done, PDF too | [#3](https://github.com/BradD06/Lumen/issues/3) |
| 3 | Player | Background and lock-screen playback, speed up to 3×, back / forward, chapters, sleep timer, mini-player, the system voice as a spare | Done | [#4](https://github.com/BradD06/Lumen/issues/4) |
| 4 | Lumen voice from the server | The player reads with the server's voice, by paragraphs; choosing a narrator; clear messages when the server or the internet is missing | Done | [#5](https://github.com/BradD06/Lumen/issues/5) |
| 5 | Highlighted text | The book text with the current sentence and word highlighted, and text settings | Done | [#6](https://github.com/BradD06/Lumen/issues/6) |
| 6 | Background music | Calm music under the voice: choice of track, volume, ducking | Done, plus music by scene | [#7](https://github.com/BradD06/Lumen/issues/7) |
| 7 | Home, library, place | Home with the current book, a library with covers and search, listening place and statistics | Done | [#8](https://github.com/BradD06/Lumen/issues/8) |
| 8 | Narrate in advance | Narrate chapters or a whole book ahead of time and listen offline | Done | [#9](https://github.com/BradD06/Lumen/issues/9) |
| 9 | AI book analysis | Finding characters and who says each line | Built in part, switched off: one narrator reads the whole book | [#10](https://github.com/BradD06/Lumen/issues/10) |
| 10 | Intonation by one narrator | The narrator reads lines with different feeling, pace and pauses | In progress: cues (whisper, shout, sigh, laugh, pause) are placed automatically | [#11](https://github.com/BradD06/Lumen/issues/11) |
| 11 | Account, sync, cloud server | The same books and place on every device, a shared server for people without their own | Mostly done: Google sync, accounts, the monthly limit and the shared server work; store purchases are not connected | [#12](https://github.com/BradD06/Lumen/issues/12) |
| 12 | Our own voice: fine-tuning | A fine-tuned model that sounds better than the stock one | Experiments; the next one is Ukrainian word stress | [#13](https://github.com/BradD06/Lumen/issues/13) |

## Later

- Release in the App Store and Google Play ([RELEASE.md](RELEASE.md)).
- An English interface.
- DOCX import (PDF was added on Nov 27, 2026).
- CarPlay and Android Auto.
- Sign in with Apple and iCloud sync.
