# Installing and running Lumen

Step by step: preparing a Mac and a Windows PC, getting the latest code, and running the app on Mac, iPhone, Windows and Android. Commands can be copied as they are.

The project uses Flutter **3.50.1** (the same version as the GitHub checks, see `.github/workflows/ci.yml`). Check yours with `flutter --version`.

## Where the code lives

| Computer | Folder |
|---|---|
| Mac | `~/Developer/Lumen` |
| Windows | `C:\dev\Lumen` |

Code moves between computers only through GitHub (repository `BradD06/Lumen`), not iCloud: iCloud makes copies like "file 2" and breaks the build. Don't put the project in `~/Desktop` or `~/Documents` on a Mac.

The first time (if there is no folder yet):

```sh
# Mac
mkdir -p ~/Developer && cd ~/Developer
git clone https://github.com/BradD06/Lumen.git
```

```powershell
# Windows (PowerShell)
mkdir C:\dev -Force; cd C:\dev
git clone https://github.com/BradD06/Lumen.git
```

## Getting the latest version

Before every run, on any computer, in the project folder:

```sh
git checkout -f main
git pull
flutter pub get
```

What these commands do:

- `git checkout -f main` switches the folder to the main version of the app (`main`). If you were looking at someone's branch (for example, a PR before it was merged), this brings you back. The `-f` flag **throws away your local changes** to project files, such as the `.DS_Store` file Finder creates in folders. Without `-f`, git refuses to switch while such files are "changed". If you edit the code yourself, commit or `git stash` first.
- `git pull` downloads everything merged since last time.
- `flutter pub get` downloads libraries if they changed.

To look at a PR before it is merged: `git fetch origin` and `git checkout -f branch-name` (the branch name is at the top of the PR). Then back: `git checkout -f main`.

## Building with a button, without the Terminal

The Lumen builder builds and installs the app with one button: it gets the latest version from GitHub (as in the steps above), builds and installs it. Mac, iPhone and iPad are built only on a Mac, Windows only on a Windows computer, Android on both.

**Install it (once per computer, after the preparation below):**
- Mac: in Finder open `~/Developer/Lumen/tool/build_panel` and double-click **Установить на Mac.command** ("Install on Mac"). If macOS won't open it: right click → "Open".
- Windows: in `C:\dev\Lumen\tool\build_panel` double-click **Установить на Windows.bat** ("Install on Windows").

After that the builder starts by itself when you log in. The buttons are in the voice server panel, tab "App" → "Build the app", or on the page http://127.0.0.1:8093 in a browser.

- **Mac**: Lumen is built, installed into Applications and opened.
- **iPhone**: connect it with a cable and unlock it; the app installs by itself (the Xcode signing from the "iPhone" section below is needed once). After 7 days just press the button again.
- **iPad**: the same with its own button. An iPhone and an iPad can be connected at the same time: each button installs on its own device. Developer Mode and trust are set up on the iPad once, as in the "iPhone" section.
- **Windows**: a running Lumen is closed, the new one is built and opened.
- **Android**: if a phone is connected by USB with debugging on, the app is installed on it. If not, an APK file is built and its folder opens.

If the project folder had changes (for example, `.DS_Store` from Finder), the builder puts them into `git stash` instead of deleting them. The builder's log on a Mac is `~/Library/Logs/lumen-builder.log`. To remove the autostart: on a Mac run `launchctl bootout gui/$UID/io.github.bradd06.lumen.builder` and delete `~/Library/LaunchAgents/io.github.bradd06.lumen.builder.plist`; on Windows delete `lumen-builder.cmd` from the startup folder (`Win+R` → `shell:startup`).

## Mac: preparation (once)

1. **Xcode** from the App Store. After installing, in the Terminal:
   ```sh
   sudo xcode-select --switch /Applications/Xcode.app/Contents/Developer
   sudo xcodebuild -runFirstLaunch
   sudo xcodebuild -license accept
   ```
2. **Homebrew** (if you don't have it): the command from https://brew.sh.
3. **Tools:**
   ```sh
   brew install git gh cocoapods
   brew install --cask flutter android-studio
   ```
   CocoaPods is needed for iPhone and Mac because the app uses plugins (audio, key storage).
4. **Android Studio** (only for Android): open it and go through the wizard with the **Standard** option; it downloads the Android SDK. Then **Settings → Languages & Frameworks → Android SDK → SDK Tools tab**, tick **Android SDK Command-line Tools (latest)** and press Apply. Then in the Terminal:
   ```sh
   flutter doctor --android-licenses   # answer y to every question
   ```
5. **Check:** `flutter doctor`. Flutter, Xcode and (if you need Android) Android toolchain should have green check marks. Chrome and Visual Studio can be ignored on a Mac.

## Mac: running

```sh
cd ~/Developer/Lumen
flutter run -d macos
```

The first build takes several minutes, later ones are faster. While the app runs from the Terminal, the `r` key applies code changes without a restart and `q` quits.

### So that the Mac doesn't ask for the password after every build

Lumen keeps keys in the Keychain. Without a permanent signature macOS treats every build as a new program and asks for the Mac password again. Once:

1. In Finder open `~/Developer/Lumen/tool/mac_signing` and double-click **Подписать Mac-версию.command** ("Sign the Mac version"). You need an Apple ID added to Xcode (a free one is enough); if there is no certificate, the script tells you where to create one.
2. Build Lumen as usual. If `codesign` asks for access to the key during the build, enter the password and press "Always Allow".
3. On the first launch Lumen asks for the password again, once per record: "Always Allow" again. Saved keys stay in place.

The Mac desktop widget needs the same signature: without it the widget is always empty ("Add a book"), because the app and the widget have no shared folder.

The script creates `macos/Runner/Configs/Team.xcconfig`, which does not get into git. To go back to the temporary signature, delete this file.

## iPhone

You need a Mac with Xcode and a cable (or an iPhone on the same Wi-Fi, after the first run over the cable).

1. **Developer Mode on the iPhone:** Settings → Privacy & Security → Developer Mode → turn it on; the phone restarts. The item appears after the iPhone has been connected at least once to a Mac with Xcode open.
2. **Signing (once):**
   ```sh
   cd ~/Developer/Lumen
   open ios/Runner.xcworkspace
   ```
   In Xcode choose **Runner** on the left → target **Runner** → tab **Signing & Capabilities**. In **Team** choose your Apple ID (if empty: Xcode → Settings → Accounts → "+" → Apple ID). If Xcode says the identifier `io.github.bradd06.lumen` is taken, add your own ending in **Bundle Identifier**, for example `io.github.bradd06.lumen.yourname`. Do the same for the target **LumenWidget** (the widget): the same Team, and the app's identifier plus `.widget`.
3. **Run** (the iPhone is connected and unlocked):
   ```sh
   flutter devices          # the iPhone should be in the list
   flutter run --release    # with several devices: flutter run --release -d <iPhone id>
   ```
   To have the gift key field on an iPhone, add `--dart-define=LUMEN_GIFT_KEYS=true` (building with a button adds it by itself). Don't add it to an App Store build: the store forbids such a field.

   `--release` is needed so that the app opens without the Mac: a debug build on an iPhone starts only from Xcode or the Terminal.
4. **Trust the developer:** on the first launch the iPhone says "Untrusted Developer". Settings → General → VPN & Device Management → your Apple ID → Trust.

The limit of a free Apple ID: an app installed this way works for **7 days**, then it has to be run again with the command from step 3. The paid Apple Developer Program ($99 a year) removes this limit and is needed for TestFlight and the App Store.

## Windows: preparation (once)

1. **Git:** https://git-scm.com/download/win (default installer settings).
2. **Flutter:** download the Flutter archive for Windows from https://docs.flutter.dev/get-started/install/windows and unpack it so that you get `C:\src\flutter` (with a `bin` folder inside). Don't put it in `C:\Program Files`: that needs administrator rights.
3. **Add Flutter to PATH** (PowerShell, no administrator rights):
   ```powershell
   [Environment]::SetEnvironmentVariable("Path", [Environment]::GetEnvironmentVariable("Path", "User") + ";C:\src\flutter\bin", "User")
   ```
   **Close and reopen PowerShell** (and VS Code if it was open), otherwise the new PATH is not picked up. Check: `flutter --version`.
4. **Visual Studio 2026 Community** (not VS Code): https://visualstudio.microsoft.com. In the installer tick the workload **Desktop development with C++**. On the right these must be ticked: **MSVC … build tools**, **C++ CMake tools for Windows**, **Windows 11 SDK** (or Windows 10 SDK). If Visual Studio is already installed: run Visual Studio Installer → "Modify" and add this workload.
5. **NuGet** (the system voice needs it during the build). In PowerShell:
   ```powershell
   winget install Microsoft.NuGet
   ```
   Close and reopen PowerShell. Check: `nuget help` prints a version.
6. **Check:** `flutter doctor`. **Visual Studio - develop Windows apps** should have a green check mark.

## Windows: running

```powershell
cd C:\dev\Lumen
flutter run -d windows
```

**Without installing Flutter:** GitHub makes a ready build for every PR and merge. Open https://github.com/BradD06/Lumen/actions (you need to be signed in to GitHub), choose the latest green CI run, download **lumen-windows** under **Artifacts** at the bottom, unpack the zip and run `lumen.exe` (don't delete the files next to it). Builds are kept for 7 days.

## Android

Preparation: on a Mac it is step 4 of "Mac: preparation". On Windows install Android Studio from https://developer.android.com/studio and do the same: the Standard wizard, **SDK Command-line Tools**, `flutter doctor --android-licenses`.

1. **USB debugging on the phone:** Settings → About phone → tap "Build number" 7 times ("You are now a developer" appears). Then Settings → System → Developer options → **USB debugging** → on. Connect the cable and allow debugging for this computer on the phone.
2. **Run:**
   ```sh
   flutter devices     # the phone should be in the list
   flutter run         # with several devices: flutter run -d <phone id>
   ```
   To keep it installed without a computer: `flutter run --release`.

**Without a computer:** GitHub Actions (as for Windows above) has the artifact **lumen-android** with the file `app-debug.apk`. Download it to the phone and open it; Android asks you to allow installing from this source.

An emulator instead of a phone: Android Studio → Device Manager → Create device, start it, then `flutter run`.

## The "Continue listening" widget

Open Lumen once first: the app itself puts the book on the widget.

- **iPhone (iOS 17 and later):** hold an empty spot on the Home Screen → "Edit" → "Add Widget" → Lumen. On the Lock Screen: hold the screen → "Customize" → "Lock Screen" → "Add Widgets" → Lumen.
- **Mac (macOS 14 and later):** right-click the desktop → "Edit Widgets" → Lumen. It needs the permanent signature (see "So that the Mac doesn't ask for the password").
- **Android:** hold an empty spot on the screen → "Widgets" → Lumen. It can be resized down to 2×2.

The widget is a separate program inside the app (`LumenWidget`) with a shared App Group folder: `group.io.github.bradd06.lumen` on iPhone, `<Team>.io.github.bradd06.lumen` on Mac. A free Apple ID allows up to 10 new identifiers in 7 days; the app with the widget takes two. Xcode creates the iPhone group in the Apple account on the first build: see the `application-groups` error in "If something doesn't work".

## Google sign-in (sync)

On iPhone sign-in works right away, on Android once Google Cloud has an Android client with this computer's SHA-1 ([SYNC.md](SYNC.md)). Mac and Windows also need a Client secret: put the file `google_sync.json` in the project root (what is in it: [SYNC.md](SYNC.md); it doesn't go to GitHub) and add `--dart-define-from-file=google_sync.json` to any run command, for example:

```sh
flutter run -d macos --dart-define-from-file=google_sync.json
```

## Checks before a PR

GitHub does this too, but you can run it yourself (in the project folder):

```sh
dart format --line-length 100 lib test packages
flutter analyze
flutter test
```

## If something doesn't work

**`flutter` is not recognized as an internal or external command** (Windows) or **`command not found: flutter`** (Mac).
Windows: check that the file `C:\src\flutter\bin\flutter.bat` exists, repeat step 3 of "Windows: preparation" and be sure to reopen PowerShell. To see PATH: `$env:Path -split ';'`. Mac: `brew install --cask flutter`, then a new Terminal window.

**`error: Your local changes to the following files would be overwritten by checkout`** (often about `.DS_Store`).
This is a Finder service file. Use `git checkout -f main`, which throws such changes away. `.DS_Store` is now in `.gitignore` and not kept in the repository, so the error only happened with old versions.

**`Unable to find suitable Visual Studio toolchain`** or CMake / MSVC errors with `flutter run -d windows`.
Parts of Visual Studio are missing. Visual Studio Installer → "Modify" → the workload "Desktop development with C++" with MSVC, CMake tools and the Windows SDK. After installing, reopen PowerShell and check `flutter doctor`.

**`nuget.exe not found. Please install it.`** with `flutter run -d windows`.
NuGet is missing: `winget install Microsoft.NuGet`, reopen PowerShell, then `flutter clean` and `flutter run -d windows` again.

**A book is not read with the Lumen voice.** The app shows the reason in full: over the player in an open book, in the mini-player, and in the "Voice server" card in Profile. "Not responding" means the server is off or can't be reached from this network; reading starts by itself once it answers. "The key doesn't fit": copy the link from the server window again and press "Paste link".

**There is no Russian system voice on the iPhone.** Settings → Accessibility → Spoken Content → Voices → Russian: download any voice.

**`cmdline-tools component is missing`** or **`sdkmanager not found`** with `flutter doctor --android-licenses`.
In Android Studio → Settings → Android SDK → SDK Tools tick **Android SDK Command-line Tools (latest)** and press Apply. Then repeat the command.

**`Android license status unknown`**: run `flutter doctor --android-licenses` and answer `y` to everything.

**The iPhone is not visible in `flutter devices`.**
The phone must be unlocked, "Trust This Computer" pressed on it, and Developer Mode on. Open Xcode → Window → Devices and Simulators: it shows whether the phone is ready.

**`No profiles for 'io.github.bradd06.lumen' were found`** or "identifier is not available".
No Team is chosen in Signing & Capabilities, or the identifier is taken: add an ending to the Bundle Identifier (step 2 of the "iPhone" section).

**`Provisioning profile … doesn't match the entitlements file's value for the com.apple.security.application-groups entitlement`** (iPhone).
The Apple account doesn't have the shared folder of the app and the widget yet, so the profile came with an empty list of groups. This happens with a new account. Xcode creates the group itself if the team is set in the project: create the file `ios/Flutter/Team.xcconfig` (it doesn't get into git) with the line `DEVELOPMENT_TEAM = your team` (10 letters and digits, the same as in `macos/Runner/Configs/Team.xcconfig`) and build again. The file is not needed after that.

**`Signing for "LumenWidget" requires a development team`** or **`doesn't support the App Groups capability`**.
The widget target has no signing chosen: step 2 of the "iPhone" section, target **LumenWidget**, the same Team.

**No Xcode build settings** during an iOS build: open Xcode once on this Mac, then build again.

**Everything on the iPhone stutters: books and chapters open in jerks.**
Most likely a debug build is running (`flutter run` without `--release`, or ▶ in Xcode with the Debug scheme). On an iPhone it is several times slower than the real one. Judge smoothness with `flutter run --release` (or `flutter run --profile` to see frames in DevTools).

**The app on the iPhone stopped opening after a week.**
The 7 days of the free signature are over. Connect the iPhone and run `flutter run --release` again.

**`CocoaPods not installed`**: `brew install cocoapods`, then `flutter run` again.

**Xcode asks to accept the license** or `xcodebuild` fails on the first run: `sudo xcodebuild -license accept` and `sudo xcodebuild -runFirstLaunch`.

**The first build is longer than usual or fails while downloading `pdfium`.**
To read PDF, the app downloads the PDFium library (about 10 MB) during the first build. It needs the internet; on an error just repeat `flutter run`.

**Strange build errors after an update**: clean and repeat:
```sh
flutter clean
flutter pub get
flutter run -d macos   # or your platform
```
