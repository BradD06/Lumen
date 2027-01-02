# Device sync

Brad, Dec 14, 2026: free sync through a Google account; a stub for Apple ID and iCloud, to be switched on once the Apple developer account is paid for.

## How it works

- The data is in the **app's hidden folder in the user's own Google Drive** (`appDataFolder`, the `drive.appdata` scope). No Lumen server is needed and nothing is paid for; the user only sees the folder's size in Drive settings, and Lumen does not see their other files.
- What is synced: books (details and the whole books: chapters, cover, illustrations), the reading and listening place per chapter and the current chapter, shelves with decorations, wood and plaques, the look of books (cover and spine and their pictures), book details and worlds, reading minutes per day (they give the daily goal, the streak and unlocked items), book marks for music by scene (`moods.<book>`), and the settings in `SyncController.syncedPrefs` (speed, voice, music, volumes, favorite voices, text look, library view, the avatar with its picture).
- Narrated chapters (Brad, Dec 28, 2026) are separate from the rest, see below.
- What is not: the voice server and its key (the key stays in the device's secure storage).
- In the cloud: `state.gz` holds all records "key → value + time of change", `book-<id>.gz` a whole book, `pic-<name>` the picture of a custom cover, spine or avatar (the name comes from its bytes, so one picture is one file). Merging is per record: the later change wins; a deleted record stays as a tombstone for half a year. A device finds its own changes by comparing with the state after the previous sync (`<app folder>/sync/<cloud>-<account>.gz`). On the first sign-in the cloud wins, so a new device doesn't overwrite other settings with its defaults. Reading minutes (`day/<device>/<day>`) and the time with each book (`bday/<device>/<book>/<day>`: read, listened, sessions, the longest one) are stored per device and added up; a device carries other devices' records as they were and doesn't delete them.
- When: at launch, when the app goes to the background and comes back, every 5 minutes, and 15 s after changes in the library, on the shelves and in the look of books; there is also a "Sync" button in the window.
- Code: the package `packages/lumen_sync` (`LibrarySync`, `SyncState`, `DriveRemote`, `GoogleDesktopAuth`, `BookPackage`), in the app `lib/sync/` (`SyncController`, `CloudAccount`, the window `sync_sheet.dart`, the keys `sync_config.dart`). In the profile: the group "Devices" → "Sync".
- Sign-in: the system Google window on iPhone and Android (package `google_sign_in`), the browser with a reply to `http://127.0.0.1:<port>` on Mac and Windows (PKCE). The sign-in is kept in the system's secure storage.

## Narrated chapters

- All devices are equal: chapters from "Narrate in advance" go to the cloud from the device where they were narrated, and any other device downloads the books chosen there. The server does not narrate them again and no hours are spent.
- **Upload** happens by itself, chapter by chapter, once a chapter is fully narrated ("Save narration to the cloud" in the "Sync" window; requests narrated earlier are uploaded too). Narration made while simply listening is uploaded with "Save to cloud" on the "Narrate in advance" screen.
- **Download** is only on request: "Download narration" in the book window, "Download" on the chapters screen, or a tap on one chapter. New chapters of that book then download by themselves. Chapters downloaded from the cloud are erased from the device after listening ("Delete finished chapters") and stay in the cloud.
- A downloaded chapter plays as a recording (`Recording`, as in the catalog): no server or internet is needed, and the server address may differ between devices. If another voice that exists here, or the system voice, is selected, that one reads.
- **Space:** audio is 96 kbit/s, about 43 MB per hour, so a 10-hour book takes about 420 MB in the user's Google Drive (15 GB are free, shared with mail and photos).
- **Files:** `voice-<book>-<chapter>-<number>.<piece>` are audio pieces of up to 4 MB, so a broken connection doesn't restart the chapter; `voice-<book>-<chapter>-<number>-<bytes>-<voice>.idx` is the list of phrases, written last: without it the chapter doesn't exist for others. One chapter has one narration, a new one replaces the old one. Abandoned pieces are removed after a day. `state.gz` says nothing about narration: a previous app version would treat unknown records as deleted.
- **When:** after every library sync, while the app is alive (open or playing). iPhone and Android wake a minimized app when they see fit; a fully closed one doesn't download, because Google sign-in is not available without a window.
- If a book is deleted, its narration leaves the cloud and all devices. "Clear narration" affects only this device.
- Code: `VoiceCloud` (`packages/lumen_sync`), `CloudVoice` (`lib/narration/cloud_voice.dart`, the list is `cloud_voice.gz` in the app folder), `CloudVoiceCard`, `CloudVoiceBar`, `NarrationController._voicedRecording`.

## Setting up Google Cloud (once)

1. Open <https://console.cloud.google.com>, sign in with Google, at the top "Select a project" → "New project", name `Lumen` → "Create".
2. Menu ☰ → "APIs & Services" → "Library" → find **Google Drive API** → "Enable".
3. Menu ☰ → "Google Auth Platform" (or "OAuth consent screen") → "Get started": App name `Lumen`, your own support email; Audience **External**; your own contact email → "Create". In "Branding" fill in Application home page `https://github.com/BradD06/Lumen`, Privacy policy link `https://github.com/BradD06/Lumen/blob/main/docs/PRIVACY.md`, Authorized domains `github.com` (without them "Publish app" is gray). **Do not upload a logo**: it starts Google's brand verification, and while that runs other people see warnings when they sign in.
4. There, "Data access" → "Add or remove scopes" → tick `.../auth/drive.appdata` (and `openid`, `email`, `profile`) → "Update" → "Save".
5. "Audience" → "Publish app" → "Confirm". Google treats `drive.appdata` as a non-sensitive scope, so no verification is needed; without this step the sign-in expires every 7 days.
6. "Clients" → "Create client" four times:
   - **Desktop app**, name `Lumen Desktop` → copy the Client ID and Client secret (for Mac and Windows);
   - **iOS**, Bundle ID `io.github.bradd06.lumen` → copy the Client ID;
   - **Web application**, name `Lumen Android` (fill in nothing else) → copy the Client ID;
   - **Android**, Package name `io.github.bradd06.lumen`, SHA-1 from the command below. Every computer has its own debug key, so if Android is built both on a Mac and on a PC, make two Android clients, one per SHA-1. Regular and `--release` builds are currently signed with the same debug key.
7. The Client IDs are not secrets and can go into the code. The Desktop Client secret must **not get into the repository**: it goes into the file `google_sync.json` (below).

SHA-1 for Android (on the computer that builds Android). The file `debug.keystore` appears after the first Android run from that computer. `keytool` comes with Android Studio (no separate Java is needed):

```sh
# Mac
"/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin/keytool" -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android | grep SHA1
```

```powershell
# Windows
& "C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe" -list -v -keystore "$env:USERPROFILE\.android\debug.keystore" -alias androiddebugkey -storepass android | findstr SHA1
```

The Client IDs of the `Lumen` project (Desktop, iOS, Web) are already the defaults in `lib/sync/sync_config.dart` (Dec 17, 2026), so iPhone and Android sign in without any files. Mac and Windows also need the Desktop Client secret: it is in the project root in the file `google_sync.json` (listed in `.gitignore`, it doesn't go to GitHub):

```json
{
  "LUMEN_GOOGLE_DESKTOP_SECRET": "GOCSPX-..."
}
```

The same file can hold `LUMEN_GOOGLE_DESKTOP_ID`, `LUMEN_GOOGLE_IOS_ID` and `LUMEN_GOOGLE_WEB_ID` to build with another Google Cloud project. Running on Mac and Windows: `flutter run -d macos --dart-define-from-file=google_sync.json` (or `-d windows`). Without the file the app works, but on Mac and Windows the "Sign in with Google" button is gray with the note "not set up yet".

- GitHub does not carry the file: it is needed both on the Mac (`~/Developer/Lumen`) and on the PC (`C:\dev\Lumen`).
- Hot reload doesn't pick up the keys: restart the whole app after changing the file.
- Running with ▶ in VS Code: in `.vscode/launch.json` add `"args": ["--dart-define-from-file=google_sync.json"]` to the Dart configuration.

Common sign-in errors: `invalid_client` means an incomplete Client ID or secret; `redirect_uri_mismatch` means `LUMEN_GOOGLE_DESKTOP_ID` is not a "Desktop app" client; "Access blocked … verification" or `access_denied` means the consent screen is still in Testing mode (step 5); on Android, a Google refusal with code 10 means there is no Android client with this computer's SHA-1, or `LUMEN_GOOGLE_WEB_ID` is not a Web client; a Drive API error after signing in means the Drive API is not enabled (step 2). Changes in Google Cloud take effect in 5–10 minutes.

iPhone also needs the "reversed" iOS Client ID in `ios/Runner/Info.plist` (`CFBundleURLTypes` → `com.googleusercontent.apps.<number>`): without it, signing in on iPhone closes the app. It was added on Dec 17, 2026; if the iOS client changes, change it too.

## Apple ID and iCloud (switched off)

The stub is `AppleAccount` in `lib/sync/cloud_account.dart` with the flag `SyncConfig.appleEnabled = false`. The "Sign in with Apple ID" button is hidden while it is off. The engine (`LibrarySync`) is the same; it only needs its own `SyncRemote`.

Once there is a paid Apple developer account ($99 a year):

1. developer.apple.com → Identifiers → `io.github.bradd06.lumen` → enable **Sign in with Apple** and **iCloud** (CloudKit), create the container `iCloud.io.github.bradd06.lumen`.
2. In Xcode, for Runner (iOS and macOS) → Signing & Capabilities → "+ Capability" → Sign in with Apple and iCloud (CloudKit, the same container).
3. In the code: the package `sign_in_with_apple`, `CloudKitRemote` (files in the private CloudKit database), `SyncConfig.appleEnabled = true`.

iCloud exists only on Mac, iPhone and iPad; Windows and Android keep Google.
