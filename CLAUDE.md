# Lumen: notes for the AI assistant

Lumen narrates text books with a neural voice (lumen-voice-server: Fish Audio Drama 3 or Qwen3-TTS): one narrator for the whole book, characters differ by intonation, music can play under the voice. There is a catalog of ready-narrated books from the server. Flutter (Dart): macOS, iOS, Windows, Android. The app interface is in Russian.

## Read first

- [docs/FEATURES.md](docs/FEATURES.md): what is already done and where the code is. Don't redo what exists; add every new visible feature there in the same PR.
- [docs/ROADMAP.md](docs/ROADMAP.md): stages in order, one GitHub issue per stage.
- [docs/DESIGN.md](docs/DESIGN.md): the "Glass" design, dark and light styles.
- [docs/PORTING.md](docs/PORTING.md): what comes from Lumen_exemple, the voice server API and pitfalls.
- [docs/SYNC.md](docs/SYNC.md): device sync through Google (Apple ID is a stub), sign-in keys.
- [docs/RUNNING.md](docs/RUNNING.md): installing and running on Mac, iPhone, Windows, Android; fixing errors. If build requirements change, update it.
- [docs/RELEASE.md](docs/RELEASE.md): App Store and Google Play release: builds, keys, store rules.

## The owner's rules

- Talk to the owner (Brad) in Russian, simply: what changed in the app, not in git. If he has to do something, give exact steps.
- Everything public in this repository is in English: README, `docs/`, this file, GitHub issues (Brad, Jan 2, 2027). The user pages (PRIVACY, TERMS, SUPPORT, DELETE_ACCOUNT, VOICE_RULES) also keep a Russian part below the English one, because the app links to them; change both.
- When a visible feature lands, update README.md and its screenshots if they no longer match.
- Nothing goes to `main` without the owner: own branch, PR, Brad merges.
- Commits are made in the owner's name, without mentioning AI (the repository is public):
  `git -c user.name=BradD06 -c user.email=173235502+BradD06@users.noreply.github.com commit -m "..."`
- No separate voices for characters (decided Nov 26, 2026).
- The interface never says «ПК» (PC), only «сервер» (server): the voice server does not always run at Brad's home.
- The server key is stored only in the system's secure storage.
- Keep this file short: design and details belong in `docs/`.

## Code and checks

- Screens are in `lib/`, logic in the `packages/` packages (dependencies only go down, diagram in FEATURES.md). Colors only from `Graphite` (two styles, check both), glass is `Glass`.
- `flutter pub get` in the root, `flutter test`, `dart test` in a package folder, formatting `dart format --line-length 100 lib test packages`. Without these checks CI on the PR is red.

## Related repositories

- [lumen-voice-server](https://github.com/BradD06/lumen-voice-server): the voice server (private: no links to it in README).
- [Lumen_exemple](https://github.com/BradD06/Lumen_exemple): the old Swift app, the source of the narration mechanics and the icon.
