# om-cryfio-mobile
Android application for OM-Cryfio, featuring client-side file encryption, secure cloud storage, wallet authentication, file management, and sharing.

## Run the app

The app talks to the deployed server, `https://api.omcryfio.online`, over any internet connection: Wi-Fi or mobile data. There is nothing to set up: no cable to the computer, no `adb reverse`, no address to pass.

### What you need

- **Flutter** with Dart `^3.13.7`. This branch is developed on Flutter `3.49.0-0.2.pre` (beta channel). The Android build uses Android Gradle Plugin 9.1.1 and Gradle 9.5.0.
- An Android phone with **USB debugging** on, or an emulator, to install the app the first time.

### Install it on a phone

```powershell
flutter run
```

Once it is installed, open it from the phone's home screen like any app: it no longer needs the computer. For a faster build that you can also send to other phones as a file (no store needed):

```powershell
flutter build apk --release
```

The file is `build\app\outputs\flutter-apk\app-release.apk`. Send it to the phone and open it (Android asks to allow installing apps from that source). It is signed with the debug key for now, so Play Protect may warn.

### Trying it

- **Register** creates an account. The server only lets invited people register: put the **invite code** (ask the team) in the "Invite code" field. The 6-digit code arrives by email; "Resend code" sends a new one after a minute. You must tick "I agree to the Terms of Service and Privacy Policy" to continue; the two links say "coming soon" until the texts exist.
- Then **log in**. In Files you can browse, create folders, upload a file (up to 100 MB), tap a file to download and open it, and from its menu rename it, move it, download it or move it to the Recycle Bin. Settings has your profile and storage, your signed-in devices (Sessions) and the Recycle Bin (restore, or delete for good). Shared and Notifications show sample data for now.
- **Delete account** (Settings, last row) explains the rules, emails a 6-digit code and schedules the deletion 30 days ahead; logging in again before then cancels it. It needs a backend that has the account-deletion endpoints (backend `release/v0.1.1`); on an older server the screen says it is not available yet.

### For development: a backend on your computer (debug builds only)

A **debug** build (`flutter run`) can be pointed at another server, such as the backend running on your computer (see the backend repository; `http://localhost:8080/actuator/health` should answer `{"status":"UP"}`). Release builds ignore this and always use the deployed server; they also refuse plain HTTP. The address is fixed when the app is built: after changing it, stop `flutter run` and start it again (a hot reload is not enough). A debug build shows the address it tried under a "cannot reach the server" error.

The local backend signs device sessions for `http://localhost:8080/api/v1/auth/refresh`, so when the app reaches it under another address, also pass `--dart-define=API_REFRESH_URL=http://localhost:8080/api/v1/auth/refresh`.

**Phone over USB.** On a phone, "localhost" is the phone itself, so forward the port first (again after unplugging the cable or restarting `adb`):

```powershell
adb reverse tcp:8080 tcp:8080
```

```powershell
flutter run --dart-define=API_BASE_URL=http://localhost:8080
```

**Phone on the same Wi-Fi.** Find the computer's address (`ipconfig`, the "IPv4 Address") and let the port through the firewall, in an administrator PowerShell:

```powershell
New-NetFirewallRule -DisplayName "Cryfio backend 8080" -Direction Inbound -Protocol TCP -LocalPort 8080 -Action Allow -Profile Private
```

Check that `http://<computer address>:8080/actuator/health` opens in the **phone's** browser, then:

```powershell
flutter run --dart-define=API_BASE_URL=http://<computer address>:8080 --dart-define=API_REFRESH_URL=http://localhost:8080/api/v1/auth/refresh
```

**Emulator.** The computer is `10.0.2.2` from inside the emulator:

```powershell
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8080 --dart-define=API_REFRESH_URL=http://localhost:8080/api/v1/auth/refresh
```

With a local backend the email code is not sent by email: the backend prints it in its console (`DEV EMAIL VERIFICATION: ... code=...`).

## Tests

```powershell
flutter analyze
flutter test
```

The tests that run Argon2 can time out when the whole suite runs at once; `flutter test --concurrency=2` avoids it.

### Against a real backend

These need a phone or emulator connected, and a test account. To create one from the computer (it asks for the details, the invite code, the code from the email and a password):

```powershell
dart run -DAPI_BASE_URL=https://api.omcryfio.online bin/backend_registration_demo.dart
```

Then run the files test. It uses the real screens on the phone against the deployed server: logs in, makes a folder, opens it, uploads a generated file of about 3 MB, renames it, downloads it and checks the bytes, deletes the file, and logs out. If the app on the phone is signed in, it logs out first.

```powershell
flutter test integration_test/files_live_test.dart --dart-define=CRYFIO_TEST_EMAIL=<email> --dart-define=CRYFIO_TEST_PASSWORD=<password>
```

Add `--dart-define=CRYFIO_TEST_FILE_KB=<size>` for another file size (up to 100 MB) and `--dart-define=CRYFIO_TEST_KEEP=true` to keep the file. The test folder (`Live test <date>`) stays, as there is no way to delete a folder yet.
