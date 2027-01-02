<p align="center">
  <img src="assets/icon/icon-rounded.png" width="128" height="128" alt="Lumen app icon">
</p>

<h1 align="center">Lumen</h1>

<p align="center">
  <b>Your books, read aloud by one expressive neural narrator.</b><br>
  An audiobook app that turns EPUB, FB2, PDF and text files into narration with word-by-word highlighting and music that follows the story. For iPhone, iPad, Mac, Windows and Android.
</p>

<p align="center">
  <a href="https://github.com/BradD06/Lumen/actions/workflows/ci.yml"><img alt="CI" src="https://github.com/BradD06/Lumen/actions/workflows/ci.yml/badge.svg?branch=main"></a>
  <img alt="Platforms" src="https://img.shields.io/badge/platforms-iOS%20%7C%20macOS%20%7C%20Windows%20%7C%20Android-3a3a40">
  <img alt="Flutter" src="https://img.shields.io/badge/Flutter-Dart-02569B?logo=flutter&logoColor=white">
  <img alt="Narration languages" src="https://img.shields.io/badge/narration-12%20languages-5a5a63">
  <img alt="Status" src="https://img.shields.io/badge/status-in%20development-F2C166">
</p>

<p align="center">
  <img src="docs/screenshots/phone-home.png" width="250" alt="Home: the book to continue, the monthly recap and other books in progress">
  &nbsp;
  <img src="docs/screenshots/phone-text.png" width="250" alt="Listening: the spoken sentence and word are highlighted in the text, with the player below">
  &nbsp;
  <img src="docs/screenshots/phone-shelves.png" width="250" alt="Library: books and decorations standing on glass shelves, light style">
</p>

Add a book you already own, press Listen, and one narrator reads it from the first chapter to the last. There are no separate voices per character: the narrator tells them apart by intonation, the way a good reader does. The text follows the voice, calm music plays quietly underneath, and you can switch to reading with your eyes at any moment without losing your place.

## Status

Lumen is in active development by one person. It runs on all five kinds of device, but it is **not in the App Store or Google Play yet**, and nothing is on sale. To try it, [build it from source](#getting-started).

The app interface is in Russian for now; books are narrated in 12 languages. The screenshots show demo data.

## Features

The full list of what works today, with the code behind each line, is in [docs/FEATURES.md](docs/FEATURES.md).

### Listening

- **Read-along text.** The spoken sentence sits on a soft plate and the spoken word on a colored one. The text scrolls with the voice; tap any word to listen from there, or scroll away and come back with one button.
- **Whole paragraphs, not single phrases.** The voice gets complete paragraphs for natural intonation, with audiobook-style pauses between them, and reads chapter titles before the text.
- **Performance cues.** When a book is first opened, the server goes through the whole text and places whispers, shouts, sighs, laughter and pauses where the story calls for them. Nothing has to be marked up by hand.
- **Music that follows the scenes.** A neural network marks the mood of each scene once (calm, joyful, sad, tense, eerie, tender, battle, mystery) and 31 tracks, nearly all public-domain (CC0) recordings, crossfade to match. You can also pick one melody or turn music off.
- **Works without a connection.** Narrate chosen chapters in advance and listen offline. While you listen, the next 20 minutes are kept ready on the device.
- **A proper player.** Background and lock-screen playback, headphone buttons, speed from 0.75× to 3×, separate narrator and music volume, and a sleep timer that finishes the sentence and fades out. Background playback works on iOS, Android and macOS; on Windows the window stays open.
- **Plain explanations.** If the voice is silent, the app says why: the server is not responding, there is no internet, the key is wrong, or the free hours are used up. The device's own voice is always available.

### Voices and languages

- **12 narration languages:** Russian, English, German, French, Spanish, Italian, Portuguese, Chinese, Japanese, Korean, Ukrainian and Polish. The language is detected from the text. Books in other languages are read by the device's own voice.
- Every narrator has a disc with its own **sound fingerprint**, a sample to play and a place in favorites.
- **Create a voice from a description** on your own voice server when it runs Qwen3-TTS: describe the voice in words, listen to three variants and keep one.

<p align="center">
  <img src="docs/screenshots/phone-voices.png" width="250" alt="Voices: the current narrator as a glass disc with a sound fingerprint">
  &nbsp;
  <img src="docs/screenshots/phone-pages.png" width="250" alt="Reading page by page with the reader settings panel">
  &nbsp;
  <img src="docs/screenshots/phone-shelf.png" width="250" alt="Decorating a shelf: a plant, a garland and the items to add">
</p>

### Reading

- **Page by page**, like an e-reader, with the same place, font and theme as the listening view.
- Three typefaces (Literata, PT Serif, Geologica), four page themes, adjustable size, line spacing, margins and warmth. Wide screens get a two-column spread.
- A reading timer with its own calm music.
- Save quotes with a long press and share them as pictures.

### Library

- **Import** EPUB, FB2 (also zipped), PDF with text and TXT, or paste text. Lumen splits the book into chapters, removes footnotes, page numbers and running headers, and keeps the illustrations. DRM-protected files and scans are not supported.
- **Shelves that look like shelves.** Books stand spine-out, cover-out or lying flat; drag them into any order and decorate the planks with plants, lamps, garlands, a cat, or cut-outs of your own photos: the background is removed on the device, and an editor adds glow, color and shadow. Some items unlock as you keep reading. A list and cards are one tap away.
- **Series and worlds** stay together in order, with a brass plaque under each series. Collections, genres, tags and search cover the rest.
- **Everything about a book on one screen:** status, ratings, characters, quotes, notes, art, and details filled in by ISBN or a barcode scan from Fantlab and Open Library.
- **Statistics:** time per book, pace and an estimated finish date, a daily goal, streaks, a reading calendar, and monthly and yearly recaps.
- **"Continue listening" widget** for iPhone, Mac and Android.

<p align="center">
  <img src="docs/screenshots/desktop-library.png" width="820" alt="Library on a wide screen: books, a cat, a candle and a globe on a shelf under a garland">
</p>

### Sync

Sign in with Google and your books, place, shelves, statistics, settings and chapters narrated in advance appear on every device. The data lives in a hidden app folder in **your own Google Drive** and moves directly between your devices and Google.

### Catalog and subscription

The app has a catalog section for ready-narrated books, and a free plan of 5 hours of narration per month that a subscription would lift. Both are built, but store purchases are not connected yet. Reading and the device's own voice are never limited.

<p align="center">
  <img src="docs/screenshots/phone-catalog.png" width="250" alt="Catalog with the book of the week, filled with demo books">
  &nbsp;
  <img src="docs/screenshots/phone-book.png" width="250" alt="A book taken off the shelf: read, listen, edit, statistics">
</p>

### Design

Glass panels over a flat neutral background, in a dark and a light style. The accent color comes from the cover of the book you are listening to, and a bookmark sticking out of the pages shows how far you have read. Details are in [docs/DESIGN.md](docs/DESIGN.md).

<p align="center">
  <img src="docs/screenshots/desktop-text.png" width="820" alt="Listening on a wide screen: a two-column spread with the spoken word highlighted">
</p>

## How the voice works

```
Lumen app  ──►  gateway (Cloudflare)  ──►  voice server (GPU, sleeps when idle)
    │            accounts, monthly limit       text preparation, cues, speech
    └──────────►  your own lumen-voice-server, if you run one
```

Speech is generated by lumen-voice-server, a separate project whose repository is private for now. It prepares the text (numbers, stress marks, the letter "ё", pauses), adds the performance cues and calls a speech model:

- **Fish Audio Drama 3** is the model the server runs now, in testing;
- **Qwen3-TTS** is the model Lumen started with. It is still supported and is used as the fallback.

The shared server starts on demand, so the first phrase after a long idle period can take a few minutes. You can also connect the app to your own server with one link; its key is kept only in the system's secure storage.

**Privacy.** No ads and no analytics. The app asks for consent before any book text leaves the device. What is sent and stored is described in the [privacy policy](docs/PRIVACY.md).

## Getting started

You need [Flutter](https://docs.flutter.dev/get-started/install) (CI uses the version set in [ci.yml](.github/workflows/ci.yml)), plus Xcode for iPhone, iPad and Mac, Visual Studio with "Desktop development with C++" for Windows, or Android Studio for Android.

```sh
git clone https://github.com/BradD06/Lumen.git
cd Lumen
flutter pub get
flutter run -d macos   # or: -d windows, an iPhone, an Android device
flutter test
```

Step-by-step setup for each platform and fixes for common errors are in [docs/RUNNING.md](docs/RUNNING.md). On iPhone, judge smoothness with `flutter run --release`.

## Project structure

```
lib/                  screens, design, narration, sync, account
packages/
  lumen_core/         models and pure logic: books, places in text, shelves, statistics
  lumen_import/       EPUB, FB2, TXT and PDF into chapters and paragraphs
  lumen_storage/      SQLite book store with append-only migrations
  lumen_voice/        voice server client, phrases, cache and queue, word timing
  lumen_player/       playback logic: narrator, sleep timer, mixing with music
  lumen_sync/         sync through the user's own Google Drive
apple/                the iPhone and Mac widget
tool/                 icons, music preparation, one-click builds, store builds
docs/                 documentation
```

Dependencies only go downward, and `test/layers_test.dart` checks it. Every pull request runs formatting, analysis, tests and builds for Android, Windows, macOS and iOS.

## Documentation

| For users | For developers |
|---|---|
| [Support](docs/SUPPORT.md) | [Features and code map](docs/FEATURES.md) |
| [Privacy policy](docs/PRIVACY.md) | [Roadmap](docs/ROADMAP.md) |
| [Terms of use](docs/TERMS.md) | [Design](docs/DESIGN.md) |
| [Voice rules](docs/VOICE_RULES.md) | [Installing and running](docs/RUNNING.md) |
| [Deleting your data](docs/DELETE_ACCOUNT.md) | [Sync](docs/SYNC.md) · [Voice API](docs/PORTING.md) · [Store release](docs/RELEASE.md) |

## Built with

Flutter · Dart · SQLite · PDFium (pdfrx) · just_audio · Google Drive · Cloudflare Workers · RunPod · Wix Madefor Display · Literata · PT Serif · Geologica

The narration mechanics and the icon come from an earlier Swift app by the same author.

## License

Lumen is free for noncommercial use: personal reading and listening, study, hobby projects, research, and use by schools, charities and other noncommercial organizations. Selling it, offering it as a paid service or using it in a commercial product requires the author's written permission. The full terms are the [PolyForm Noncommercial License 1.0.0](LICENSE.md).

The fonts in `assets/fonts` are under the SIL Open Font License (see the `OFL*.txt` files next to them). Music credits are in [assets/music/LICENSES.txt](assets/music/LICENSES.txt).
