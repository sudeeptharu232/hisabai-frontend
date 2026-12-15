# HisabAI: choosing the API address (F0.4)

The app never falls back to a hosted server on its own.

| Build | `API_BASE_URL` given? | What happens |
|---|---|---|
| debug / profile | no | uses `http://10.0.2.2:8000` (the Android **emulator's** name for your computer) |
| debug / profile | yes | uses it (`http` or `https`) |
| release | no | the app starts on an error screen: "HisabAI is not configured" |
| release | yes, `https://...` | uses it |
| release | yes, `http://...` | the same error screen (Android blocks plain HTTP in release builds) |

A release build cannot be stopped at *build* time from Dart code, so the check happens when the app
starts. Always pass the address when you build a release.

## 1. Android emulator

Backend (the default `127.0.0.1` is enough, the emulator reaches it as `10.0.2.2`):

```bash
php artisan serve --port=8000
```

App (no flag needed):

```bash
flutter run
```

## 2. Physical Android phone (same Wi-Fi as your computer)

Find your computer's LAN address (macOS):

```bash
ipconfig getifaddr en0
```

Backend must listen on all interfaces:

```bash
php artisan serve --host=0.0.0.0 --port=8000
```

App (replace the address):

```bash
flutter run --dart-define=API_BASE_URL=http://192.168.1.20:8000
```

If the phone cannot connect: check the phone and computer are on the same network, and that the
computer's firewall allows port 8000. The connection check on the sign-in screen shows the address
the app is using.

## 3. Release build (APK or app bundle)

The address must be `https`:

```bash
flutter build apk --release --dart-define=API_BASE_URL=https://YOUR-API-HOST
flutter build appbundle --release --dart-define=API_BASE_URL=https://YOUR-API-HOST
```

F0 does not change signing: release builds are still signed with the debug key until that is set up.
