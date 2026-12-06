# Golaghor — how to release an update

Every release APK is signed with the **Golaghor release key**. Phones accept an
update only when it has the same key, so the key must never be lost.

## The release key (back it up!)

| File | Where | In git? |
|---|---|---|
| Release key | `C:\Users\HP\golaghor-keys\golaghor-release.jks` | No (outside the project) |
| Passwords + path | `E:\KrishiSync\android\key.properties` (copy in `C:\Users\HP\golaghor-keys\key.properties`) | No (git-ignored) |

Back up the whole `C:\Users\HP\golaghor-keys` folder to Google Drive **and** a pen
drive. If it is lost, no future update can install over the app.

Release key fingerprints (already needed in Firebase for login OTP):

- SHA-1: `D0:72:AE:48:DF:BD:AA:CC:B8:B3:42:C9:7D:0B:27:67:F2:E9:59:A4`
- SHA-256: `00:B2:0C:51:41:0A:1A:B7:CA:7C:01:BF:D7:0D:54:2E:CA:A8:CB:B3:9B:56:87:4E:93:05:0E:19:F6:3D:CF:BB`

A release build stops with an error if `key.properties` is missing, so a wrong
key is never used by accident.

## Release pipeline (GitHub Actions) — the normal way

`.github/workflows/release.yml` builds and publishes the APK on GitHub's
servers, so no laptop build is needed.

**To release:** change `version:` in `pubspec.yaml` (e.g. `1.0.9+10` →
`1.0.10+11`), write what is new in `release-notes.json` (`en` and `bn`),
commit, push to `main`. The pipeline starts by itself:

1. reads the version; stops if `v<version>` is already released;
2. puts the private files in place from the repository secrets;
3. runs `flutter analyze` and `flutter test` (a failure stops the release);
4. builds the signed arm64 APK and checks it has the Golaghor release key;
5. publishes the GitHub Release `v<version>` with `golaghor-<version>.apk`
   (notes = `release-notes.json`);
6. updates Firestore `appConfig/android` (`latestVersionCode`,
   `latestVersionName`, `apkUrl`, `changelogBn`, `changelogEn`), so phones
   show the update dialog. `minVersionCode` is never changed by the pipeline.
   Step 6 needs the secret `FIREBASE_SERVICE_ACCOUNT_BASE64`; without it, or
   with `"announce": false` in `release-notes.json`, it is skipped.

Watch it: GitHub → **Actions** → *Release APK* (about 15–25 minutes). It can
also be started by hand there with **Run workflow**.

To release to GitHub first and tell phones later (e.g. to try the APK on
one phone): set `"announce": false`, and when ready do step 5 of the manual
list below by hand.

### Secrets (set once)

The pipeline needs the files that are not in git. On the laptop that has
them, with `gh` signed in:

```
cd D:\Project\GolaGhor
powershell -ExecutionPolicy Bypass -File tools\set_release_secrets.ps1
```

It sends: the release key and its passwords (from `android/key.properties`),
`google-services.json`, `firebase_options.dart` and `app_secrets.dart`.
Add `-FirebaseKey D:\path\service-account.json` to also send the Firebase
key for step 6. Run it again when one of these files changes. GitHub keeps secrets
encrypted; they cannot be read back, and they are not given to pull requests
from forks. Anyone who can push to this repository can use them in a
workflow, so keep push access to trusted people.

## Steps for every new release (by hand, if the pipeline cannot be used)

1. **Bump the version** in `pubspec.yaml`, e.g. `version: 1.0.1+2` → `1.0.2+3`.
   The number after `+` (the build number) must go up by 1 every time.
2. **Build** (PowerShell):
   ```
   cd E:\KrishiSync
   flutter build apk --release --split-per-abi
   ```
   The phone APK is `build\app\outputs\flutter-apk\app-arm64-v8a-release.apk`.
   Rename it to e.g. `golaghor-1.0.2.apk`.
3. **GitHub Release**: github.com/asifiqbal247/KrishiSync → *Releases* →
   *Draft a new release* → tag `v1.0.2` → title `Golaghor 1.0.2` → drag in the
   APK → *Publish release*.
4. **Copy the link**: on the release page, right-click the APK → *Copy link
   address*. It looks like
   `https://github.com/asifiqbal247/KrishiSync/releases/download/v1.0.2/golaghor-1.0.2.apk`.
5. **Firebase console** → Firestore → `appConfig` → `android` → edit:
   - `latestVersionCode` (number) = the build number, e.g. `3`
   - `latestVersionName` (string) = `1.0.2`
   - `apkUrl` (string) = the link from step 4
   - `changelogBn` / `changelogEn` (string) = what is new
   - `minVersionCode` (number): leave as is for a normal update. Raise it
     (e.g. to `3`) only when older versions must not be used any more:
     they then get the update dialog without "পরে".
6. **Testers** (optional): Firebase console → *App Distribution* → upload the
   same APK → choose the *testers* group → *Distribute*.

## What users see

On the next app start (after the splash), phones with an older build get
"নতুন আপডেট এসেছে" with the changes, **এখন আপডেট** and **পরে**. Update
opens the link in the browser; Android then asks to install. The first time,
Android asks to allow "Install unknown apps" for Chrome: allow it. The app
updates over the old one, and users stay logged in.
