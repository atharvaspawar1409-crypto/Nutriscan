# Building an APK

## Option A: test APK for your own phone or a demo (recommended for now)

This build talks to the backend on your computer over your Wi-Fi.

```powershell
cd D:\nutriscan\app
flutter build apk --debug --dart-define-from-file=config/dev.json
```

The file is `app\build\app\outputs\flutter-apk\app-debug.apk`. It's about 170 MB, because debug builds
include developer tools. Install it with `flutter install`, or share it over Wi-Fi as described in
[SETUP.md](SETUP.md#6-run-on-your-phone).

For the demo, the computer must be running the backend, and the phone must be on the same Wi-Fi.

## Option B: release APK (small and fast, for sharing publicly)

Release builds are much smaller, about 20 MB per phone type. Android blocks plain `http://` in them, so
**the backend must be hosted somewhere with an `https://` address** first, for example a small cloud VM or
container service with Tesseract installed. Then:

1. Create `app/config/prod.json` (git-ignored) with the same three keys, using the HTTPS backend address:
   ```json
   {
     "SUPABASE_URL": "https://abcd1234.supabase.co",
     "SUPABASE_PUBLISHABLE_KEY": "sb_publishable_...",
     "API_BASE_URL": "https://api.your-domain.example"
   }
   ```
2. **Create your own signing key.** Do this once, and keep the file and passwords safe and **out of Git**:
   ```powershell
   & "C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe" -genkey -v `
     -keystore D:\keys\nutriscan-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
   ```
3. Create `app/android/key.properties` (git-ignored):
   ```properties
   storeFile=D:\\keys\\nutriscan-upload.jks
   storePassword=<the password you chose>
   keyAlias=upload
   keyPassword=<the password you chose>
   ```
   Without this file, release builds are signed with the debug key. That's fine for a test, but the
   Play Store won't accept it.
4. Build:
   ```powershell
   cd D:\nutriscan\app
   flutter build apk --release --split-per-abi --dart-define-from-file=config/prod.json
   ```
   Most modern phones need `app-arm64-v8a-release.apk` from `build\app\outputs\flutter-apk\`.
   For the Play Store, build an app bundle instead: `flutter build appbundle --release --dart-define-from-file=config/prod.json`.

## Before a public release

- Host the backend with HTTPS, and keep `SUPABASE_URL` in its environment.
- In Supabase **Authentication → URL Configuration**, keep the `com.nutriscan.nutriscan://login-callback`
  redirect. Set up your own email (SMTP) sender, because Supabase's built-in one sends only a few emails per hour.
- Bump `version:` in `app/pubspec.yaml` for every release (e.g. `1.0.1+2`).
- Run all tests (see [TESTING.md](TESTING.md)) and the manual phone checklist.
