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

Lumen turns the text books you already have into audiobooks. Add your own EPUB, FB2, PDF or plain text file, and one narrator reads the whole book with a neural voice (Qwen3-TTS from [lumen-voice-server](https://github.com/BradD06/lumen-voice-server)). There are no separate voices per character: the narrator tells them apart by intonation, the way a good reader does. Calm background music can play quietly under the voice. You can also simply read: page by page, like an e-reader, with your place shared between reading and listening.

The app looks and feels like a music player: the text scrolls like song lyrics with the spoken word lit in sand, in the same calm page look as the reader, and a mini-player follows you around the app. All your books stand together on shelves you decorate yourself, and a daily reading goal keeps the habit going. A catalog of ready-narrated books sits next to your own. Everything syncs between your devices through your own Google account.

<p align="center">
  <img src="docs/screenshots/phone-home.png" width="250" alt="Home: the book to continue with its cover across the screen">
  &nbsp;
  <img src="docs/screenshots/phone-catalog.png" width="250" alt="Catalog in the light style: book of the week and genres">
  &nbsp;
  <img src="docs/screenshots/phone-text.png" width="250" alt="The chapter text, like song lyrics, with the player below">
</p>

## Features

Lumen is being built stage by stage (see [Roadmap](#roadmap)). The full, checked list of what works today, with the code behind each line, is in [docs/FEATURES.md](docs/FEATURES.md) (in Russian).

### 🎧 Listening
- **Text like song lyrics.** A pinned header with a small cover, chapter and book. The paragraph being read is white, the ones already read fade out; the current sentence sits on a soft grey plate and the spoken word on a sand one. The text follows the voice, and tapping any word reads from there. It uses the reader's font, theme, column and margins.
- **Mini-player** above the bottom island on every screen while a book plays: cover, book and chapter, pause and next phrase, a thin progress line. Tap it to go back to the book.
- One narrator for the whole book: the first phrase starts fast, then the voice reads whole paragraphs for natural intonation, with audiobook-style pauses between them. Phrases are cached on the device and the next ones are prepared in advance.
- Separate volume for the narrator and the background music (eight calm tracks), speed 0.75–3×, sleep timer (5–60 min or end of chapter).
- Reading with your eyes: a reading timer (10–60 min) with the same calm music, which fades out when the time is up.
- Keeps playing in the background and on the lock screen, with cover and controls there and on headphones.
- When the server can't be reached, Lumen says plainly which it is (server not responding, no internet, wrong key), keeps waiting for about a minute, then reads with the device's own voice until the server is back.

### 📖 Reading and shelves
- **Read page by page.** Nothing on screen but the text and a faint chapter and page line. Tap the edges (or use the arrow keys and Space) to turn pages. A tap in the middle brings up the same header as when listening and, instead of a player, a reader panel: a page slider for the chapter and Chapters · Font · Theme · Margins buttons (another tap hides it all); the read / listen switch always sits top right. Each settings card has its own reset: Literata, PT Serif or Geologica, size, lines per page, justified or left; themes Paper · Dusk · Graphite · Ink with a warmer / dimmer light. On a wide screen it is a two-page spread. Reading and listening share one place in the book and one look: the text under the voice uses the same font, theme, column and margins as the pages, and can be adjusted from the player's Text tab. Each book reopens the way you last used it.
- **Your bookshelves.** Every book in the Library stands in one long row that wraps from plank to plank, drawn like the real thing: spines in the cover's color with the title running up, books you can turn cover-out, a plank of the wood you pick under each row. Drag books into any order you like; a new book goes to the end.
- **Find and group books.** Search the shelf by title, author, series, genre, tag or collection. Make your own genres and collections (a book can be in several, and nothing leaves the shelf). Tap a series plaque to rename the whole series, renumber it, or add and remove books in one go.
- **Decorate them**: a plant, lamp, candle, bookend, cat, globe, picture, hourglass, and things that hang from the plank edge (lights, icicles, snow, bunting, ivy, a hanging pot, a star). Drag things into place with your finger, stretch a garland by its ends, pick the wood (walnut, oak, graphite, glass), the wall color and a warm light. New items unlock as you keep reading day after day.
- **Edit a book**: one screen with everything about it. Cover and spine look, status (want to read, reading, finished, rereading, paused, dropped; reading and finished are set by themselves until you pick one), a rating out of 10 with half points, genres and tags, year, pages, ISBN (scan the barcode or type the number, and the cover, author, year, pages and description are filled in from open databases), series and number, language, start and finish dates (a month is enough), description and your impressions. Tabs for quotes (long-press a paragraph while reading → «To quotes», then listen or read from that place), notes and art (make one the cover, a shelf figurine or a character picture). **One world** keeps a whole saga together: its series and books stand side by side on the shelf in order.
- **Book stats**: tap any book (on a shelf, in Covers or List, or on Home) and it flies out cover-first with its buttons: read, listen, edit, turn (on a shelf), stats, and «Delete from library» at the very bottom. Stats show how much is read and what's left at your own pace with a finish date, time spent reading and listening, days with the book and your streak, sessions, and the last two weeks as bars.
- **Daily goal**: a card in the profile with today's minutes out of 30, your streak and the week as dots. Minutes count both while you read pages and while the voice reads.

<p align="center">
  <img src="docs/screenshots/phone-pages.png" width="250" alt="Reading page by page with the reader settings panel">
  &nbsp;
  <img src="docs/screenshots/phone-shelf.png" width="250" alt="Decorating the shelf: books, a plant, a garland and the items to add">
  &nbsp;
  <img src="docs/screenshots/phone-shelves.png" width="250" alt="Library: all your books on the shelves, with a switch to a list or cards">
</p>

### 🔄 Sync between devices
- Sign in with Google in Profile → Devices → Sync. Your place in every book, the books themselves with their chapters, covers and pictures, your shelves and decorations, reading minutes and streak, and settings (voice, speed, music, text look) are the same on every device.
- Free and without a Lumen account: the data lives in a hidden Lumen folder in your own Google Drive. Lumen syncs on start, when it goes to the background and back, every 5 minutes and after changes. Sign in with Apple ID is prepared and comes later.

### 🏪 Catalog
- **Ready-narrated books** from the voice server, in carousels by genre on Home and in the Catalog, with a book of the week and search. A book page shows the author, year, length, narrator, what it is about and an excerpt or introduction, and plays a free sample.
- A subscription opens the whole catalog; a single book can be bought for good once it is listed in the store.

### 📚 Books and library
- **Library** shows your own books three ways: shelves, a list or cards, plus authors and finished books.
- **Add your own book**: EPUB, FB2 (also zipped), PDF with text and TXT, or paste a story from the clipboard. On a computer, just drop the file into the window. Lumen splits it into chapters, drops footnotes, page numbers and running headers, joins lines back into paragraphs and reads Russian encodings (Windows-1251, KOI8-R) correctly. Illustrations from EPUB and FB2 stay in the text, in color.
- **Library** in the Apple Music manner: Shelves · Books, search by title or author, Books · Authors · Finished, and a grid of recently added covers. Books without a cover get a colored one with their title.
- A book opens straight into its text, at the exact paragraph where you stopped: the cover grows to the centre of the screen, then the text appears.

<p align="center">
  <img src="docs/screenshots/phone-book.png" width="250" alt="A catalog book page: cover, author, year, what it is about">
  &nbsp;
  <img src="docs/screenshots/phone-voices.png" width="250" alt="Voices: your narrator as a record with its own sound fingerprint, and the list of voices">
</p>

### 🎙 Voices
- Every voice is a **record** with its own sound fingerprint, unique to each voice. Your narrator is on top with a sample to play; below are All · Recent · Favorites, and a tap picks another narrator.
- **Create your own voice from a description**: describe it in words (or start from a template), the server makes three variants to listen to, and the one you keep reads your books right away.
- Connect the voice server with one link copied from its window. The server key is kept only in the system's secure storage.

### 🪟 Design
- Two styles, **dark and light**, or follow the system. Neutral colors: navy graphite, sand and grey-blue. Covers, shelves and decorations stay in full color, and the app icon changes with the style.
- A floating island at the bottom with five sections: Home, Catalog, Library, Add, Voices (⌘1…⌘5, Ctrl on Windows). The profile is a round button in the top-left corner with your avatar; inside a book the island hides and a back button takes its place.
- Details: [docs/DESIGN.md](docs/DESIGN.md) (in Russian).

<p align="center">
  <img src="docs/screenshots/desktop-pages.png" width="820" alt="Reading on a wide screen: a two-page spread with the reader settings panel">
</p>
<p align="center">
  <img src="docs/screenshots/desktop-home.png" width="820" alt="Home on a wide screen: the book to continue and genre carousels">
</p>
<p align="center">
  <img src="docs/screenshots/desktop-catalog.png" width="820" alt="Catalog on a wide screen in the light style">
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
lib/                  screens: shell, island and mini-player, home, catalog, library, shelves, book text, page reader, full player, voices, sync, theme
packages/
  lumen_core/         models and pure logic: Book, Chapter, Line (speaker + emotion), places in text, shelves, reading days
  lumen_import/       EPUB, FB2 and TXT parsers, PDF layout into chapters and paragraphs
  lumen_storage/      SQLite book store with append-only migrations
  lumen_voice/        narration core: sentences and paragraphs, voice server client, phrase cache and queue, word timing
  lumen_player/       playback: the voice and background music as two tracks
  lumen_sync/         sync through the user's own cloud (Google Drive), without Flutter
tool/make_icons.py    draws every app icon from one source
docs/                 FEATURES, ROADMAP, DESIGN, PORTING (what comes from Lumen_exemple), RUNNING, SYNC
```

Dependencies only go downward (screens → player → voice → core, sync → storage → core, import → core); `test/layers_test.dart` checks it. Every pull request runs formatting, analysis, tests and builds for all four platforms.

## Related

- [lumen-voice-server](https://github.com/BradD06/lumen-voice-server): the Qwen3-TTS voice server.
- [Lumen_exemple](https://github.com/BradD06/Lumen_exemple): the earlier Swift notes app, where the narration mechanics and the icon come from.

## Built with

Flutter · Dart · SQLite · PDFium (pdfrx) · Google Drive · Qwen3-TTS · Geologica · Literata · PT Serif

## License

Lumen is free for noncommercial use: personal reading and listening, study, hobby projects, research, and use by schools, charities and other noncommercial organizations. Selling it, offering it as a paid service or using it in a commercial product is not allowed without the author's written permission. The full terms are the [PolyForm Noncommercial License 1.0.0](LICENSE.md).

The fonts in `assets/fonts` are under the SIL Open Font License (see the `OFL*.txt` files next to them).
