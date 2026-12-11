# Setup guide

This guide assumes Windows 10/11 and no prior experience. It takes about an hour the first time, and most of
that is downloads. Every command is for **PowerShell**.

## 1. Install the tools

| Tool | Download | Notes |
|------|----------|-------|
| Git | <https://git-scm.com/download/win> | Default options are fine. |
| Flutter SDK | <https://docs.flutter.dev/get-started/install/windows/mobile> | Unzip to a folder without spaces, e.g. `D:\dev\flutter`, and add its `bin` folder to your user PATH. |
| Android Studio | <https://developer.android.com/studio> | Open it once and finish the setup wizard. It installs the Android SDK. |
| Python 3.12+ | <https://www.python.org/downloads/> | Tick "Add python.exe to PATH". |
| Tesseract OCR 5 | <https://github.com/UB-Mannheim/tesseract/wiki> | Install to the default `C:\Program Files\Tesseract-OCR`. |
| VS Code (optional) | <https://code.visualstudio.com/> | Add the Flutter and Python extensions. |

Then check everything:

```powershell
flutter doctor --android-licenses   # answer y to each licence
flutter doctor                      # Flutter and Android toolchain should show [√]
py --version
& "C:\Program Files\Tesseract-OCR\tesseract.exe" --version
```

**Low on space on C:?** The Android SDK (about 7 GB) and the Gradle download cache (about 4 GB) can live on
another drive. This project's laptop uses `D:\Android\Sdk` and `D:\dev\.gradle`:

```powershell
flutter config --android-sdk D:\Android\Sdk
[Environment]::SetEnvironmentVariable('ANDROID_HOME', 'D:\Android\Sdk', 'User')
[Environment]::SetEnvironmentVariable('GRADLE_USER_HOME', 'D:\dev\.gradle', 'User')
```

## 2. Get the code

```powershell
git clone <your repository URL> D:\nutriscan
cd D:\nutriscan
```

## 3. Create the Supabase project (database and login)

1. Sign up at <https://supabase.com> and click **New project**. Choose a region close to you and save the
   database password somewhere safe. The app does not need it.
2. **Create the tables:** open **SQL Editor → New query**, paste the whole of
   `supabase/migrations/20261209000001_initial_schema.sql`, and click **Run**. You should see "Success".
3. **Check the security rules (optional):** paste `supabase/tests/database_tests.sql` into a new query and
   run it. The last result should say `ALL DATABASE TESTS PASSED`. The test data is rolled back.
4. **Allow the app's login link:** open **Authentication → URL Configuration → Redirect URLs → Add URL** and add
   `com.nutriscan.nutriscan://login-callback`.
5. **Find your keys:** open **Project Settings → API Keys**. You need:
   - the **Project URL** (looks like `https://abcd1234.supabase.co`)
   - the **publishable key** (starts with `sb_publishable_`)

   ⚠️ Never put the **secret** / **service_role** key in the app, in chat or in Git. NutriScan never needs it.

## 4. Configure and start the backend

```powershell
cd D:\nutriscan\backend
py -3 -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
Copy-Item .env.example .env
notepad .env        # set SUPABASE_URL=<your Project URL>, save
.\.venv\Scripts\python.exe -m uvicorn app.main:app --host 0.0.0.0 --port 8000
```

Open <http://localhost:8000/health>. You should see `"ocr_available": true` and `"auth_configured": true`.
If Windows Firewall asks about Python, allow it on **Private networks** only.

Leave this window open while you use the app.

## 5. Configure the app

Find this computer's Wi-Fi address with `ipconfig` (look for *IPv4 Address* under *Wireless LAN adapter Wi-Fi*,
e.g. `192.168.1.2`).

```powershell
cd D:\nutriscan\app
Copy-Item config\dev.example.json config\dev.json
notepad config\dev.json
```

```json
{
  "SUPABASE_URL": "https://abcd1234.supabase.co",
  "SUPABASE_PUBLISHABLE_KEY": "sb_publishable_...",
  "API_BASE_URL": "http://192.168.1.2:8000"
}
```

`config/dev.json` is git-ignored. If a value is missing, the app opens a setup screen that names the missing
key instead of crashing.

## 6. Run on your phone

1. On the phone, open **Settings → About phone** and tap **Build number** 7 times. Then open
   **Developer options** and turn on **USB debugging**.
   - On Xiaomi/Redmi/POCO, also turn on **Install via USB** and **USB debugging (Security settings)**.
2. Connect the phone by USB and tap **Allow** on the phone.
3. Put the phone on the **same Wi-Fi** as the computer.

```powershell
cd D:\nutriscan\app
flutter pub get
flutter devices                                   # your phone should be listed
flutter run --dart-define-from-file=config/dev.json
```

**If the USB install keeps failing** (common on Xiaomi phones), build the APK and download it over Wi-Fi:

```powershell
flutter build apk --debug --dart-define-from-file=config/dev.json
mkdir D:\nutriscan\app\build\share -Force
Copy-Item build\app\outputs\flutter-apk\app-debug.apk D:\nutriscan\app\build\share\NutriScan.apk
D:\nutriscan\backend\.venv\Scripts\python.exe -m http.server 8001 --bind 0.0.0.0 --directory D:\nutriscan\app\build\share
```

On the phone, open `http://<computer IP>:8001/NutriScan.apk` in Chrome and install it. Press **Ctrl+C**
in PowerShell to stop sharing the file afterwards.

## 6b. Host the backend in the cloud (works on any network)

The backend is set up for [Render](https://render.com)'s free plan with `render.yaml` and `backend/Dockerfile`
(the Dockerfile also installs Tesseract).

1. Push this repository to GitHub.
2. On Render: **New + → Blueprint**, pick the repository, enter `SUPABASE_URL` when asked, and deploy.
3. Put the service address (for example `https://nutriscan-api-xxxx.onrender.com`) in `API_BASE_URL` in
   `app/config/dev.json` and `app/config/prod.json`, then rebuild the app.

Render redeploys automatically after every push. On the free plan the server sleeps after 15 minutes without
requests and takes up to a minute to wake up; the app pings it on start so it's usually awake by the first scan.

### 6c. Optional: the Claude label reader (most accurate text extraction)

Tesseract is free but struggles with curved, glossy, blurry or tiny print. With an Anthropic API key the
server reads each photo with Claude's vision instead, and falls back to Tesseract automatically if Claude
can't be reached. Each scan costs a small amount on your Anthropic account, and the photo is sent to
Anthropic's API to be read (NutriScan still stores nothing).

1. Create an API key at <https://platform.claude.com> (Settings → API keys) and add billing credit there.
2. On Render: open the service → **Environment** → add `ANTHROPIC_API_KEY` with the key as the value → Save.
   Never put the key in the app, in Git or in chat. For local runs, put it in `backend/.env` instead.
3. Render restarts the server. `GET /health` now shows `"vision_reader": "claude-opus-5-5"`.

Optional settings: `VISION_MODEL` (default `claude-opus-5-5`), `VISION_EFFORT` (`low` by default; `medium`
or `high` think longer on hard photos at a higher cost). Delete the key to turn the reader off.

## 7. Moving the project to another computer

1. Install the tools (step 1) and clone the repository (step 2).
2. Recreate the two git-ignored files: `backend/.env` (step 4) and `app/config/dev.json` (step 5). Update the
   IP address in `API_BASE_URL` for the new computer.
3. The Supabase project stays the same. You don't need to run the migration again.
4. Rebuild and install the app (step 6).

## Troubleshooting

| Problem | Fix |
|---------|-----|
| App says "Can't reach the scanning server" | The backend window must be running, and the phone must be on the same Wi-Fi. Check that `API_BASE_URL` matches the computer's current IP (`ipconfig`). |
| Email confirmation link opens a browser error | Add `com.nutriscan.nutriscan://login-callback` to Supabase Redirect URLs (step 3.4), and open the email **on the phone**. |
| Gradle hangs downloading, "Connection timed out" | Some networks break IPv6 for Java. `app/android/gradle.properties` already forces IPv4. Retry the build. |
| `Could not close incremental caches` during build | This happens when the project and the Flutter package cache are on different drives. `kotlin.incremental=false` in `gradle.properties` fixes it. |
| `NDK ... did not install` | Run `sdkmanager "ndk;28.2.13676358"` from `<Android SDK>\cmdline-tools\latest\bin`, wrapped in `cmd /c "..."` so the `;` is not split. |
| `"ocr_available": false` | Install Tesseract, or set `TESSERACT_CMD` in `backend/.env` to the full path of `tesseract.exe`. |
