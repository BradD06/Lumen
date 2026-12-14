<p align="center">
  <img src="assets/icon/icon-rounded.png" width="128" height="128" alt="Lumen app icon">
</p>

<h1 align="center">Lumen</h1>

<p align="center">
  <b>Your books, read aloud by a calm neural voice.</b><br>
  An audiobook app that narrates EPUB, FB2, PDF and text books with Qwen3-TTS, for Mac, iPhone, Windows and Android.
</p>

<p align="center">
  <img alt="Platforms" src="https://img.shields.io/badge/platforms-macOS%20%7C%20iOS%20%7C%20Windows%20%7C%20Android-3a3a40">
  <img alt="Flutter" src="https://img.shields.io/badge/Flutter-Dart-02569B?logo=flutter&logoColor=white">
  <img alt="Voice" src="https://img.shields.io/badge/voice-Qwen3--TTS-5a5a63">
  <img alt="Status" src="https://img.shields.io/badge/status-in%20development-F2C166">
</p>

---

Lumen turns the text books you already have into audiobooks. Add an EPUB, FB2, PDF or plain text file, or pick a ready book from the catalog, and one narrator reads the whole book with a neural voice (Qwen3-TTS from [lumen-voice-server](https://github.com/BradD06/lumen-voice-server)). There are no separate voices per character: the narrator tells them apart by intonation, the way a good reader does. Calm background music can play quietly under the voice.

The app looks and feels like a music player: the book spins as a vinyl record while it is read, the text scrolls like song lyrics with the spoken word lit in amber, and a mini-player follows you around the app.

<p align="center">
  <img src="docs/screenshots/phone-home.png" width="250" alt="Home: the book that is playing, recently added books and the mini-player above the island">
  &nbsp;
  <img src="docs/screenshots/phone-player.png" width="250" alt="Full-screen player: the book cover as the label of a spinning vinyl record">
  &nbsp;
  <img src="docs/screenshots/phone-text.png" width="250" alt="The chapter text, like song lyrics, with the player below">
</p>

## Features

Lumen is being built stage by stage (see [Roadmap](#roadmap)). The full, checked list of what works today, with the code behind each line, is in [docs/FEATURES.md](docs/FEATURES.md) (in Russian).

### 🎧 Listening
- **Full-screen player with a vinyl record.** The book cover is the record's round label; it spins with a tonearm on it while the voice reads, and an amber ring shows how much of the chapter is done. Below: chapter and book, a thick amber progress bar with time and speed, −15 s / previous phrase / pause / next phrase / +15 s, narrator volume, and a row of Text · Voice · Music · Chapters · Sleep. On a wide screen the record is on the left and the sentence being read is shown next to the controls.
- **Text like song lyrics.** A pinned header with a small cover, chapter and book. The paragraph being read is white, the ones already read fade out; the current sentence sits on a soft grey plate and the spoken word on an amber one. The text follows the voice, and tapping any word reads from there. One tap switches between the text and the record; each book remembers its view.
- **Mini-player** above the bottom island on every screen while a book plays: cover, book and chapter, pause and next phrase, a thin amber progress line. Tap it to go back to the book.
- One narrator for the whole book: the first phrase starts fast, then the voice reads whole paragraphs for natural intonation, with audiobook-style pauses between them. Phrases are cached on the device and the next ones are prepared in advance.
- Separate volume for the narrator and the background music (two calm tracks of our own), speed 0.75–3×, sleep timer (5–60 min or end of chapter).
- Keeps playing in the background and on the lock screen, with cover and controls there and on headphones.
- When the server can't be reached, Lumen says plainly which it is (server not responding, no internet, wrong key), keeps waiting for about a minute, then reads with the device's own voice until the server is back.

### 📚 Books, catalog and library
- **Catalog**: books narrated in advance on the voice server, on shelves by category. Each book shows how many chapters are ready; ready chapters play the recorded sound, so they work without the server once downloaded.
- **Add your own book**: EPUB, FB2 (also zipped), PDF with text and TXT, or paste a story from the clipboard. On a computer, just drop the file into the window. Lumen splits it into chapters, drops footnotes, page numbers and running headers, joins lines back into paragraphs and reads Russian encodings (Windows-1251, KOI8-R) correctly. Illustrations from EPUB and FB2 stay in the text, in color.
- **Library** in the Apple Music manner: search by title or author, Books · Authors · Finished, and a grid of recently added covers. Books without a cover get a colored one with their title.
- A book opens straight into its text, at the exact paragraph where you stopped: the cover grows to the centre of the screen, then the text appears.

<p align="center">
  <img src="docs/screenshots/phone-catalog.png" width="250" alt="Catalog: books narrated in advance on the server">
  &nbsp;
  <img src="docs/screenshots/phone-library.png" width="250" alt="Library: search, Books, Authors, Finished and recently added covers">
  &nbsp;
  <img src="docs/screenshots/phone-voices.png" width="250" alt="Voices: each voice is a record in a sleeve with its own sound fingerprint">
</p>

### 🎙 Voices
- Every voice is a **record in a sleeve** with its own sound fingerprint ring, unique to each voice. Tap the record to hear a phrase in that voice, tap the sleeve to make it the narrator. Below: All · Recent · Favorites.
- **Create your own voice from a description**: describe it in words (or start from a template), the server makes three variants to listen to, and the one you keep reads your books right away.
- Connect the voice server with one link copied from its window. The server key is kept only in the system's secure storage.

### 🪟 Design «Графит»
- A dark graphite look on every platform: a flat dark-grey background, glass panels, black, grey and white only, with amber just for the spoken word and progress. Book covers and pictures stay in full color.
- Big bold titles and paired white / grey buttons, in the manner of Apple Music.
- A floating glass island at the bottom with five sections: Home, Catalog, Add, Library, Voices (⌘1…⌘5, Ctrl on Windows). The profile is a round glass button in the top-left corner; inside a book the island hides and a back button takes its place.
- Details: [docs/DESIGN.md](docs/DESIGN.md) (in Russian).

<p align="center">
  <img src="docs/screenshots/desktop-player.png" width="820" alt="The player on a wide screen: the record on the left, the sentence being read and the controls on the right">
</p>
<p align="center">
  <img src="docs/screenshots/desktop-home.png" width="820" alt="Home on a wide screen with the mini-player above the island">
</p>

## Roadmap

The plan is in [docs/ROADMAP.md](docs/ROADMAP.md) (in Russian): thirteen stages, one [GitHub issue](https://github.com/BradD06/Lumen/issues) each, from the project foundation and the voice core through the player, background music and offline narration to AI analysis of who speaks each line and a fine-tuned voice of our own.

## Getting started

You need [Flutter](https://docs.flutter.dev/get-started/install) (the version CI uses is in [.github/workflows/ci.yml](.github/workflows/ci.yml)), plus Xcode for Mac and iPhone, Visual Studio with "Desktop development with C++" for Windows, or Android Studio for Android.

```sh
flutter pub get
flutter run -d macos   # or: -d windows, an iOS simulator, an Android device
flutter test
```

Step-by-step setup for each platform and fixes for common errors (in Russian): [docs/RUNNING.md](docs/RUNNING.md). On iPhone, judge smoothness with `flutter run --release`.

The voice comes from [lumen-voice-server](https://github.com/BradD06/lumen-voice-server) (Qwen3-TTS on a machine with an NVIDIA graphics card). The app works without it: books can still be added and read.

## Project structure

```
lib/                  screens: shell, island and mini-player, home, catalog, library, book text, full player, voices, theme
packages/
  lumen_core/         models and pure logic: Book, Chapter, Line (speaker + emotion), places in text
  lumen_import/       EPUB, FB2 and TXT parsers, PDF layout into chapters and paragraphs
  lumen_storage/      SQLite book store with append-only migrations
  lumen_voice/        narration core: sentences and paragraphs, voice server and catalog client, phrase cache and queue, word timing
  lumen_player/       playback: the voice and background music as two tracks
tool/make_icons.py    draws every app icon from one source
docs/                 FEATURES, ROADMAP, DESIGN, PORTING (what comes from Lumen_exemple), RUNNING
```

Dependencies only go downward (screens → player → voice → core, storage → core, import → core); `test/layers_test.dart` checks it. Every pull request runs formatting, analysis, tests and builds for all four platforms.

## Related

- [lumen-voice-server](https://github.com/BradD06/lumen-voice-server): the Qwen3-TTS voice server.
- [Lumen_exemple](https://github.com/BradD06/Lumen_exemple): the earlier Swift notes app, where the narration mechanics and the icon come from.

## Built with

Flutter · Dart · SQLite · PDFium (pdfrx) · Qwen3-TTS · Onest
