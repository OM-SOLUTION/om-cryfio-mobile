# OM-Cryfio Mobile

**The Android app for OM-Cryfio, an end-to-end encrypted file storage service.**

Files are encrypted on the phone before they are uploaded. The app handles registration, login, folders, uploads and downloads. The password, the private key and the contents of your files never leave the phone in a readable form.

[Features](#features) · [Security model](#security-model) · [Architecture](#architecture) · [Quick start](#quick-start) · [Configuration](#configuration) · [Testing](#testing) · [Release](#release) · [Contributing](#contributing)

**Related repositories:** [om-cryfio-backend](https://github.com/OM-SOLUTION/om-cryfio-backend) (REST API) and [om-cryfio-admin](https://github.com/OM-SOLUTION/om-cryfio-admin) (administration platform).

Current version: 0.1.1. The app is built with Flutter and Dart and is developed for ENSAH (2026-2027).

## Features

- **Registration** with an invite code, email verification and a consent box for the Terms of Service and Privacy Policy
- **Password login without sending the password**, using SRP-6a
- **Device-bound sessions** that renew themselves, with a list of signed-in devices in Settings
- **File browser** with folders, a breadcrumb, list and grid views, rename and move
- **Encrypted uploads and downloads**, up to 100 MB per file, sent directly to cloud storage. Tap a file to decrypt it and open it in another app.
- **Recycle Bin** to restore a file or delete it for good. The backend deletes binned files after 7 days.
- **Profile and storage usage**
- **Account deletion** with a 30-day grace period. Logging in again before the end cancels it.
- **Maintenance mode**: when the server reports maintenance, the app shows a waiting page and resumes by itself.

Not available yet, because the backend has no endpoint for it: sharing, notifications, deleting folders, file versions, favourites, search, editing the profile, changing the password and password recovery. The Shared and Notifications screens say they are coming soon, and so do the Terms of Service and Privacy Policy links, until those texts exist.

## Security model

The phone is the only place where plaintext and unlocked keys exist.

| Data | What the server has |
|---|---|
| Password | Never sent. The server stores an SRP verifier. |
| Private key | A backup encrypted on the phone with a key derived from the password. |
| File contents | Ciphertext only. |
| File keys | Wrapped for the account that owns the file. |
| **File and folder names, file sizes** | **Readable by the server.** |
| Email, name, username, device names | Readable by the server. |

How the keys and files are protected:

- **Identity:** at registration the phone generates an X25519 key pair that does not depend on the password.
- **Password derivation:** Argon2id (64 MiB, 3 iterations, parallelism 4) runs once on the phone. HKDF-SHA256 splits the result into a backup key and an SRP secret. Backups with weaker parameters than these are rejected.
- **Backup:** AES-256-GCM, with the account id bound into the authenticated data, so a backup cannot be moved to another account.
- **Files:** each file version gets its own random AES-256-GCM key. The file is cut into 1 MiB chunks. Every chunk is authenticated together with a hash of the header, its position and a final-chunk flag, so reordering, truncation and header tampering are detected.
- **File keys:** wrapped with an ephemeral X25519 exchange, HKDF-SHA256 and AES-256-GCM. The server stores the envelope as opaque bytes.
- **Device binding:** login and token refresh are signed with a P-256 key generated on the phone. Its private half never leaves the device.
- **Transfers:** uploads and downloads use short-lived links issued by the backend. The access token is never sent to the storage service.
- **Sign-out:** unlocked keys live in memory only and are wiped when the session ends. Decrypted files opened for viewing are removed from the cache at app start and at sign-out.

The file container, the key envelope and the backup are versioned. Changing a layout or a derivation requires a new version, and the old one must stay readable.

## Architecture

```mermaid
flowchart LR
    App["Mobile app<br/>encrypts and decrypts,<br/>holds the keys"]
    API["Backend API<br/>accounts, sessions,<br/>folders, storage links"]
    Blob[("Cloud storage<br/>encrypted files")]

    App -->|JSON over HTTPS| API
    App <-->|encrypted bytes| Blob
```

The app reaches cloud storage only through temporary links issued by the backend, so file bytes never pass through the API. An upload works like this:

```mermaid
sequenceDiagram
    participant App
    participant API
    participant Blob as Cloud storage

    App->>App: Encrypt the file (background isolate)
    App->>API: Start upload (size, SHA-256, wrapped file key)
    API-->>App: Temporary upload link
    App->>Blob: Upload encrypted blocks
    App->>API: Complete upload
    API-->>App: 202 Accepted, verifying
    App->>API: Check the upload status
    API-->>App: Active
```

The file shows up in the list once the backend has checked its size and hash. A download goes the other way: the app asks for a temporary link and the wrapped file key, downloads the ciphertext, and decrypts it in a background isolate.

### Tech stack

| Area | Technology |
|---|---|
| Language and framework | Dart `^3.13.7`, Flutter 3.49 (beta channel) |
| State and navigation | Riverpod, go_router |
| Networking | Dio |
| Crypto | `cryptography` and PointyCastle (pure Dart) |
| Secrets on the device | `flutter_secure_storage` |
| Files | `file_picker`, `open_filex`, `path_provider` |
| Android build | Android Gradle Plugin 9.1.1, Gradle 9.5.0 |

## Quick start

You need Flutter on the beta channel, and an Android phone with USB debugging turned on or an emulator.

**1. Clone the repository and fetch the packages**

```bash
git clone https://github.com/OM-SOLUTION/om-cryfio-mobile.git
cd om-cryfio-mobile
flutter pub get
```

**2. Run the app**

```bash
flutter run
```

The app talks to the deployed server, `https://api.omcryfio.online`, over any connection. There is no cable to keep, no port to forward and no address to pass. Once installed, it opens from the home screen and no longer needs the computer.

**3. Register and log in**

Register with the invite code (ask the team), tick the consent box, enter the six-digit code that arrives by email, and choose a password. Then log in with that email and password.

**4. Try the main flows**

- In Files, use the Add button to upload a file or create a folder. Tap a file to download and open it.
- The three-dot menu on a file offers Download, Rename, Move and Move to Recycle Bin. On a folder it offers Rename and Move.
- Settings has your profile and storage, the devices you are signed in on, the Recycle Bin and Delete account.

Delete account explains the rules, emails a six-digit code and schedules the deletion 30 days ahead. It needs a backend with the account-deletion endpoints (backend `release/v0.1.1` or later); on an older server the screen says it is not available yet.

To get an installable file for other phones, which Android asks to allow installs from:

```bash
flutter build apk --release
```

The file is `build/app/outputs/flutter-apk/app-release.apk`. The app is locked to portrait orientation.

### Use a backend on your computer

Only debug builds (`flutter run`) can use another server. Run the backend from its own repository and check that `http://localhost:8080/actuator/health` answers `{"status":"UP"}`. The address is fixed when the app is built, so after changing it stop `flutter run` and start it again: a hot reload is not enough. A debug build shows the address it tried under a "cannot reach the server" error.

**Phone on USB.** On the phone, `localhost` is the phone itself, so forward the port first (again after unplugging the cable or restarting `adb`):

```powershell
adb reverse tcp:8080 tcp:8080
flutter run --dart-define=API_BASE_URL=http://localhost:8080
```

**Phone on the same Wi-Fi.** Find the computer's IPv4 address with `ipconfig`, then allow the port through the firewall, in an administrator PowerShell:

```powershell
New-NetFirewallRule -DisplayName "Cryfio backend 8080" -Direction Inbound -Protocol TCP -LocalPort 8080 -Action Allow -Profile Private
```

Check that `http://<computer address>:8080/actuator/health` opens in the phone's browser, then:

```powershell
flutter run --dart-define=API_BASE_URL=http://<computer address>:8080 --dart-define=API_REFRESH_URL=http://localhost:8080/api/v1/auth/refresh
```

**Emulator.** The computer is `10.0.2.2` from inside the emulator:

```powershell
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8080 --dart-define=API_REFRESH_URL=http://localhost:8080/api/v1/auth/refresh
```

With a local backend the email codes are not sent: the backend prints them in its console, in lines that start with `DEV EMAIL VERIFICATION` and `DEV ACCOUNT DELETION`. Cloud storage may also be unavailable locally, in which case uploads and downloads cannot be tried.

## Configuration

These are build-time defines passed with `--dart-define`. Release builds ignore them.

| Define | Purpose |
|---|---|
| `API_BASE_URL` | Server address. Defaults to `https://api.omcryfio.online`. |
| `API_REFRESH_URL` | The address the server expects inside token-refresh proofs. Defaults to `<API_BASE_URL>/api/v1/auth/refresh`. A local backend signs `http://localhost:8080/api/v1/auth/refresh`, so set it whenever the app reaches that backend under another address. |

The live tests (see [Testing](#testing)) take `CRYFIO_TEST_EMAIL`, `CRYFIO_TEST_PASSWORD`, `CRYFIO_TEST_FILE_KB` and `CRYFIO_TEST_KEEP`.

## Testing

```bash
flutter analyze
flutter test --concurrency=2
```

The tests that run Argon2 can time out when the whole suite runs at full concurrency, which is why `--concurrency=2` is recommended. To run a single file or test:

```bash
flutter test test/widget_test.dart
flutter test --plain-name "<test name>"
```

New code should add no analyzer findings.

### Command-line demos

The crypto and API layers are plain Dart and run without a device.

| Command | What it does |
|---|---|
| `dart run bin/file_crypto_demo.dart` | Encrypt and decrypt round trip with tamper checks |
| `dart run -DAPI_BASE_URL=<server> bin/backend_registration_demo.dart` | Creates an account on a server. It asks for the details, the invite code, the emailed code and a password. Use it to make a test account. |
| `dart run bin/registration_payload_demo.dart` | Prints the registration payload from fixed test values |
| `dart run bin/backend_login_demo.dart` | Runs an SRP login against a live backend |

### Tests against a real backend

These need a phone or emulator and an existing test account. The files test drives the real screens against the deployed server: it logs in, creates a folder, opens it, uploads a generated file of about 3 MB, renames it, downloads it and checks the bytes, deletes the file and logs out. If the app on the phone is signed in, the test logs out first.

```bash
flutter test integration_test/files_live_test.dart --dart-define=CRYFIO_TEST_EMAIL=<email> --dart-define=CRYFIO_TEST_PASSWORD=<password>
```

Add `--dart-define=CRYFIO_TEST_FILE_KB=<size>` for another file size (up to 100 MB) and `--dart-define=CRYFIO_TEST_KEEP=true` to keep the file. The test folder, named `Live test <date>`, stays, because folders cannot be deleted yet. `integration_test/session_live_test.dart` checks sign-in and session handling in the same way, with the same email and password defines.

## Project structure

```text
lib/
├── main.dart             Entry point. Asks the server for maintenance status, then starts the app.
├── app/                  App widget, router, bottom navigation shell
├── core/
│   ├── crypto/           Identity, password derivation, file encryption, key envelopes, device key
│   └── network/          Dio clients (plain and authenticated), response envelope, retry policy
├── features/
│   ├── auth/             Registration, SRP login, sessions, device key storage
│   ├── files/            Folders, uploads and downloads, Recycle Bin, move
│   ├── account_deletion/ Request and confirm account deletion, grace-period notice
│   ├── maintenance/      Maintenance status check and waiting page
│   ├── settings/         Settings, profile and sessions screens
│   ├── sharing/          Shared screen (coming soon)
│   └── notifications/    Notifications screen (coming soon)
└── ui/                   Theme and shared widgets
bin/                      Command-line demos
test/                     Unit and widget tests
integration_test/         Tests that run on a device against a live backend
android/                  Android project (application id online.omcryfio.app)
API Integration Guide.md  Backend API reference, written for version 0.1.0
```

Inside a feature, `data/` holds API clients and services, `application/` holds Riverpod providers and flows, `domain/` holds plain models, and `presentation/` holds screens. Shared crypto lives in `lib/core/crypto/`, not under `features/`.

## Release

Release builds always use the deployed server and refuse plain HTTP. To sign with your own key, create `android/key.properties`. Git ignores it, as it does `*.keystore` and `*.jks` files. Without it, the release build is signed with the debug key and Play Protect may warn.

```properties
storeFile=<path to your keystore>
storePassword=<store password>
keyAlias=<key alias>
keyPassword=<key password>
```

For the Play Store, build an app bundle instead of an APK:

```bash
flutter build appbundle --release
```

## Contributing

1. Create a feature branch from `main`.
2. Add tests, then run `flutter analyze` and `flutter test --concurrency=2`.
3. Open a pull request into `main` and request a review.

Keep in mind:

- **Crypto, API clients and services** stay free of Flutter imports, because the `bin/` demos import them and run on plain Dart.
- **Styling** comes from the shared theme in `lib/ui/theme/` and the widgets in `lib/ui/widgets/`, not from per-screen values.
- **Scrolling screens under the bottom bar** add the bottom inset to the end of their list, because the bar floats over the content.
- **Nested rounded shapes** use an outer radius equal to the inner radius plus the gap between them, with the same gap on every side.
- **Architecture, storage, key handling and wire formats** are agreed with the backend team. Do not change them silently.
- **Tests that pump the whole app** override `authGateProvider` with `AuthGate.signedIn`. Tests that show Files override `filesRepositoryProvider` with `SampleFilesRepository()`.
- **Secrets**, such as `android/key.properties` and test account passwords, are never committed.
