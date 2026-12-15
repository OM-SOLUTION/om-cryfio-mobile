# om-cryfio-mobile
Android application for OM-Cryfio, featuring client-side file encryption, secure cloud storage, wallet authentication, file management, and sharing.

## Run the app

### What you need

- **Flutter** with Dart `^3.13.7`. This branch is developed on Flutter `3.49.0-0.2.pre` (beta channel). The Android build uses Android Gradle Plugin 9.1.1 and Gradle 9.5.0.
- The **backend** running on your computer (see the backend repository). Check it in the computer's browser: `http://localhost:8080/actuator/health` should answer `{"status":"UP"}`.
- An Android phone with **USB debugging** on, or an emulator.

The app calls `http://localhost:8080` unless told otherwise. **On a phone, "localhost" is the phone itself**, so use one of the two ways below.

### On a phone, over USB (easiest)

Forward the phone's port 8080 to your computer, then run:

```powershell
adb devices
```

```powershell
adb reverse tcp:8080 tcp:8080
```

```powershell
flutter run
```

`adb reverse` is lost when the cable is unplugged or `adb` restarts: run it again. If more than one device is connected, add `-s <device id>` to `adb` and `-d <device id>` to `flutter run`.

### On a phone, over Wi-Fi

1. Put the phone and the computer on the same network.
2. Find the computer's address (`ipconfig` on Windows, the "IPv4 Address").
3. Let the port through the firewall. On Windows, in an administrator PowerShell:

   ```powershell
   New-NetFirewallRule -DisplayName "Cryfio backend 8080" -Direction Inbound -Protocol TCP -LocalPort 8080 -Action Allow -Profile Private
   ```

4. Open `http://<computer address>:8080/actuator/health` in the **phone's** browser. If it does not answer, the app will not reach it either (check the network and the firewall).
5. Run the app with that address:

   ```powershell
   flutter run --dart-define=API_BASE_URL=http://<computer address>:8080
   ```

### On an emulator

The computer is `10.0.2.2` from inside the emulator:

```powershell
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8080
```

### Against the production server

The deployed backend is `https://api.omcryfio.online`. No `adb reverse` is needed:

```powershell
flutter run --dart-define=API_BASE_URL=https://api.omcryfio.online
```

Registering there needs the **invite code** (ask the team) in the register form's "Invite code" field, and the email code arrives by real email.

### If it says it cannot reach the server

- Use a **debug** run (`flutter run`). Plain HTTP is only allowed in debug builds.
- In a debug build the app shows the address it tried under the error. Check that it is the one you expect.
- The address is fixed when the app is built: after changing `--dart-define`, stop `flutter run` and start it again (a hot reload is not enough).

### Trying it

- **Register** creates an account. The email code is not sent by email in development: the backend prints it in its console (`DEV EMAIL VERIFICATION: ... code=...`).
- Then **log in**. In Files you can browse, create folders, rename, upload a file (up to 100 MB) and tap a file to download and open it. Shared, Notifications and the Profile page show sample data for now.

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

Then run the files test. It uses the real screens on the phone: logs in, makes a folder, opens it, uploads a generated file of about 3 MB, renames it, downloads it and checks the bytes, deletes the file, and logs out. If the app on the phone is signed in, it logs out first.

```powershell
flutter test integration_test/files_live_test.dart --dart-define=API_BASE_URL=https://api.omcryfio.online --dart-define=CRYFIO_TEST_EMAIL=<email> --dart-define=CRYFIO_TEST_PASSWORD=<password>
```

Add `--dart-define=CRYFIO_TEST_FILE_KB=<size>` for another file size (up to 100 MB) and `--dart-define=CRYFIO_TEST_KEEP=true` to keep the file. The test folder (`Live test <date>`) stays, as there is no way to delete a folder yet.
