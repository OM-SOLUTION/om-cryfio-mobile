# om-cryfio-mobile
Android application for OM-Cryfio, featuring client-side file encryption, secure cloud storage, wallet authentication, file management, and sharing.

## Run the app

### What you need

- **Flutter** with Dart `^3.13.7`. This branch is developed on Flutter `3.49.0-0.2.pre` (beta channel). The Android build uses Android Gradle Plugin 9.1.1 and Gradle 9.5.0.
- The **backend** running on your computer, with its Docker services (database, Redis and the Garage file store; see the backend repository). Check it in the computer's browser: `http://localhost:8080/actuator/health` should answer `{"status":"UP"}`.
- An Android phone with **USB debugging** on, or an emulator.

The app calls `http://localhost:8080` unless told otherwise. **On a phone, "localhost" is the phone itself**, so use one of the two ways below.

### On a phone, over USB (easiest)

Forward the phone's ports 8080 (backend) and 3900 (file store) to your computer, then run:

```powershell
adb devices
```

```powershell
adb reverse tcp:8080 tcp:8080
```

```powershell
adb reverse tcp:3900 tcp:3900
```

```powershell
flutter run
```

`adb reverse` is lost when the cable is unplugged or `adb` restarts: run it again. If more than one device is connected, add `-s <device id>` to `adb` and `-d <device id>` to `flutter run`.

### On a phone, over Wi-Fi

This reaches the backend only. Uploading and downloading files also needs the file store, which the backend's `compose.yaml` publishes on the computer itself (`127.0.0.1`), so use USB for files.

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

For files, also set `GARAGE_PRESIGNER_ENDPOINT=http://10.0.2.2:3900` in the backend's `.env` and restart it: that is the address the app is given for file contents.

### If it says it cannot reach the server

- Use a **debug** run (`flutter run`). Plain HTTP is only allowed in debug builds.
- In a debug build the app shows the address it tried under the error. Check that it is the one you expect.
- The address is fixed when the app is built: after changing `--dart-define`, stop `flutter run` and start it again (a hot reload is not enough).

### Trying it

- **Register** creates an account. The email code is not sent by email in development: the backend prints it in its console (`DEV EMAIL VERIFICATION: ... code=...`).
- Then **log in**. In Files you can browse, create folders, upload a file (up to 50 MiB) and tap a file to download and open it. Uploading and downloading need the account to have been registered on this phone, because its key backup is kept there.
- Shared, Notifications and the Profile page show sample data for now.

## Tests

```powershell
flutter analyze
flutter test
```

The tests that run Argon2 can time out when the whole suite runs at once; `flutter test --concurrency=2` avoids it.
