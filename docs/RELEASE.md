# Releasing to the App Store and Google Play

Lumen is not in the stores yet. This page describes how the store builds are made and what the project already does to meet the stores' rules.

## Building files for the stores

On a Mac, open `~/Developer/Lumen/tool/release` in Finder and double-click **Собрать для магазинов.command** ("Build for the stores"). Get the latest `main` first ([RUNNING.md](RUNNING.md)). The files land on the desktop in the folder «Lumen для магазинов» ("Lumen for the stores"):

- `Lumen-<version>-<build>.aab` → Google Play Console;
- `Lumen-<version>-<build>.ipa` → App Store Connect through the **Transporter** app.

The same from the Terminal: `tool/release/build_stores.sh` (optionally with `android` or `ios`).

**Google Play key.** The first run creates the folder `~/LumenKeys` with the upload key and its password. Keep a separate copy and give it to no one. It never gets into the repository, which is public. Google replaces a lost upload key on request.

**Apple Team ID.** The script asks for it once (developer.apple.com/account → Membership details) and saves it in `ios/Flutter/Team.xcconfig`, also outside git.

**The build number** is the number of changes in the project and grows by itself. **The version** (`1.0.0`) is set in two places: `version` in `pubspec.yaml` and `appVersion` in `lib/app_links.dart`; a test compares them.

## What the project does to meet the store rules

| Rule | Where |
|---|---|
| Consent before book text is sent to a neural network (App Store 5.1.2) | `lib/narration/text_consent.dart`, `NarrationController.asksConsent`; without consent the voice server is not connected to the narrator |
| Deleting cloud data and revoking access (App Store 5.1.1) | `SyncController.deleteCloud`, `signOut` |
| No "coming soon" stubs (App Store 2.1) | the Apple ID button is hidden while `SyncConfig.appleEnabled = false` |
| Narration stays out of the iCloud backup | `ios/Runner/AppDelegate.swift`, `keepPhrasesOutOfBackup` |
| iOS privacy manifest | `ios/Runner/PrivacyInfo.xcprivacy`; if the set of data changes, update it and the store questionnaires |
| Support, documents, licenses and version inside the app | `lib/screens/about_group.dart`, links in `lib/app_links.dart` |
| Android: target version 36, 16 KB memory pages, signing | `android/app/build.gradle.kts`, `tool/release/check_16kb.py`, checked in CI |

`LUMEN_GIFT_KEYS` must not be passed to an App Store build: rule 3.1.1 forbids our own keys that lift the limit.

## Store products

- Subscription: `lumen_monthly`.
- A catalog book for good: a non-consumable purchase named `lumen_book_<id>`, where `<id>` is the book's number in the server panel, "Catalog" tab. Until the product exists the app does not show the "Buy for good" button; only the subscription remains.

## After publishing on Google Play

Google signs the app with its own key, so Google sign-in on Android starts working only after the SHA-1 from the Play Console ("App integrity" → "App signing") is added as an **Android** client in Google Cloud ([SYNC.md](SYNC.md), step 6).
