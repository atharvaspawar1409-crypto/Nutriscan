<div align="center">

<img src="docs/images/logo.png" alt="NutriScan logo" width="110">

# NutriScan

**Know What's Inside. Read Labels More Carefully.**

A reading aid for people with food allergies. Photograph an ingredient list, check the text, and see the reason for every match.

![Status](https://img.shields.io/badge/Status-Prototype-yellow)
![Platform](https://img.shields.io/badge/Platform-Android-3DDC84?logo=android&logoColor=white)
![Not a medical device](https://img.shields.io/badge/Not_a_medical_device-reading_aid_only-orange)
![Flutter](https://img.shields.io/badge/Flutter-3.50%2B-02569B?logo=flutter&logoColor=white)
![Python](https://img.shields.io/badge/Python-3.14%2B-3776AB?logo=python&logoColor=white)
![FastAPI](https://img.shields.io/badge/FastAPI-009688?logo=fastapi&logoColor=white)
![Supabase](https://img.shields.io/badge/Supabase-3ECF8E?logo=supabase&logoColor=white)

[Screenshots](#screenshots) · [How it works](#how-scanning-works) · [Quick start](#quick-start) · [Privacy](#privacy) · [Docs](#documentation)

<br>

<img src="docs/images/demo.gif" alt="NutriScan scanning an ingredient list and showing a result" width="260">

</div>

---

> [!WARNING]
> NutriScan is a reading aid, not a medical device. It never says a product is "safe". A green result means only that *no selected allergen was found in the readable text*. Always check the full packaging.

You photograph the ingredient list, check the text the app reads, and NutriScan compares it with the allergens in your allergy profile. It shows a clear result with the reason for every match.

| Result | Meaning |
|--------|---------|
| 🔴 **Potential allergen detected** | A selected allergen or one of its other names appears in the ingredients. |
| 🟡 **Manual verification required** | Something is unclear: an ambiguous ingredient, unreadable text, or an unclear "may contain" statement. |
| 🟢 **No selected allergen detected** | The readable text was analysed and nothing matched. This does not guarantee the product is allergen-free. |

## Screenshots

### Getting started

<table>
  <tr>
    <td align="center"><img src="docs/images/01-login.jpg" alt="Log in screen with the NutriScan mascot" width="170"></td>
    <td align="center"><img src="docs/images/02-signup.jpg" alt="Create account screen" width="170"></td>
    <td align="center"><img src="docs/images/03-home.jpg" alt="Home screen with active profile, saved scans and shortcuts" width="170"></td>
    <td align="center"><img src="docs/images/06-profile-edit.jpg" alt="Edit profile with common allergen chips, a custom allergen and notes" width="170"></td>
  </tr>
  <tr>
    <td align="center"><b>Log in</b></td>
    <td align="center"><b>Create account</b></td>
    <td align="center"><b>Home</b></td>
    <td align="center"><b>Allergy profile</b><br><sub>Chips and custom allergens</sub></td>
  </tr>
</table>

### Scanning and results

<table>
  <tr>
    <td align="center"><img src="docs/images/07-scan.jpg" alt="Camera scanner with guide frame, flash, gallery and manual entry buttons" width="170"></td>
    <td align="center"><img src="docs/images/08-result-top.jpg" alt="Red result: potential allergens found, with a warning that the text may be incomplete" width="170"></td>
    <td align="center"><img src="docs/images/09-result-matches.jpg" alt="List of matches, each with the ingredient, the reason and the label text" width="170"></td>
    <td align="center"><img src="docs/images/10-result-check.jpg" alt="Check these yourself list with an unclear peanut match" width="170"></td>
  </tr>
  <tr>
    <td align="center"><b>Scan</b><br><sub>Guide frame, flash, gallery</sub></td>
    <td align="center"><b>Result</b><br><sub>Colour, icon and text</sub></td>
    <td align="center"><b>Why each match</b><br><sub>Ingredient and label text</sub></td>
    <td align="center"><b>Check these yourself</b><br><sub>Unclear matches</sub></td>
  </tr>
</table>

<details>
<summary><b>More screens</b></summary>

<br>

<table>
  <tr>
    <td align="center"><img src="docs/images/04-home-explore.jpg" alt="Home shortcuts: scan, profiles, history, alternatives, insights, settings" width="150"></td>
    <td align="center"><img src="docs/images/05-profiles.jpg" alt="List of allergy profiles with the active profile highlighted" width="150"></td>
    <td align="center"><img src="docs/images/11-result-precautions.jpg" alt="May contain statements, analysed ingredients and result actions" width="150"></td>
    <td align="center"><img src="docs/images/12-alternatives.jpg" alt="Alternative product search by food type" width="150"></td>
  </tr>
  <tr>
    <td align="center"><sub>Home shortcuts</sub></td>
    <td align="center"><sub>Profiles</sub></td>
    <td align="center"><sub>"May contain" and actions</sub></td>
    <td align="center"><sub>Alternatives</sub></td>
  </tr>
</table>

</details>

### The three results

<table>
  <tr>
    <td align="center"><img src="docs/images/4-result-red.png" alt="Red result: potential allergen detected" width="200"></td>
    <td align="center"><img src="docs/images/4-result-yellow.png" alt="Yellow result: manual verification required" width="200"></td>
    <td align="center"><img src="docs/images/4-result-green.png" alt="Green result: no selected allergen detected" width="200"></td>
  </tr>
  <tr>
    <td align="center">🔴 <b>Potential allergen detected</b></td>
    <td align="center">🟡 <b>Manual verification required</b></td>
    <td align="center">🟢 <b>No selected allergen detected</b></td>
  </tr>
</table>

## Features

| | Feature | What it does |
|---|---------|--------------|
| 🏠 | **Home** | Dashboard with your active profile, saved-scan count, latest scan and shortcuts to every part of the app. |
| 👤 | **Accounts** | Sign up, email confirmation, log in, password reset, staying logged in, log out and account deletion (Supabase Auth). |
| 🧾 | **Allergy profiles** | Several profiles (for example "Me", "Mum"), 9 common allergens as chips, your own custom allergens, notes, and one active profile. |
| 📷 | **Scanner** | Live camera with a guide frame, flash, gallery upload, crop and rotate. |
| 🔍 | **Photo checks** | Catches blur, darkness, glare, tiny text, cut-off labels and "no text" *before* reading, with a tip to fix each one. |
| 🔤 | **Text reading (OCR)** | Google ML Kit reads the label on the phone. If it can't, the server cleans up the image (OpenCV) and reads it with Tesseract. You can edit the text before analysis, because OCR makes mistakes. |
| ⚙️ | **Allergen engine** | Exact, phrase, synonym and context matches, careful fuzzy matching and ambiguous terms. "May contain" statements are listed separately. |
| 🎯 | **Results** | Status shown by colour, icon *and* text, an explanation for each match, a "check these yourself" list and the full ingredient list. |
| 🕘 | **History** | Saved scans with search, result and date filters, details, deleting one scan and clearing all. |
| 🛒 | **Alternative products** | Shows only verified product records. The product database is empty by default, so you see an honest "not available yet" message, never invented products. |
| 📚 | **Nutrition insights** | General, educational label-reading guides. These are not medical advice. |
| 🔔 | **Notifications** | In-app notices for account, profile and saved-scan events, created only when something real happens. |

## How scanning works

```mermaid
flowchart LR
    A["📷 Photo"] --> B{"Photo check"}
    B -- "Problem found" --> C["Tip to retake"]
    C --> A
    B -- "Looks readable" --> D["Google ML Kit<br>(on the phone)"]
    D -- "Text read" --> G["✏️ You review the text"]
    D -- "Can't read" --> E["Server: OpenCV + Tesseract"]
    E --> G
    E -. "optional" .-> F["Claude reader<br>(needs ANTHROPIC_API_KEY)"]
    F -.-> G
    G --> H["Allergen engine"]
    H --> I["🔴 🟡 🟢 Result + reasons"]
```

Only the text and the result are saved, and only if you tap *Save scan*.

## What's in this repository

```
nutriscan/
├── app/          Flutter app (Android first, iOS-ready structure)
├── backend/      FastAPI server: OpenCV image clean-up, Tesseract OCR, allergen engine
├── supabase/     Database migration (tables, security rules) and database tests
└── docs/         Setup, testing, architecture and APK build guides
```

## Quick start

New to Flutter or Python? Follow **[docs/SETUP.md](docs/SETUP.md)** step by step.

**You need:** Flutter, Python 3.14+, a Supabase project, and [Tesseract 5](https://github.com/tesseract-ocr/tesseract) installed separately and available on your PATH. The backend can't read images without it.

### 1. Backend

<details>
<summary><b>🪟 Windows (PowerShell)</b></summary>

```powershell
cd backend
py -3 -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
Copy-Item .env.example .env        # then fill in SUPABASE_URL
.\.venv\Scripts\python.exe -m uvicorn app.main:app --host 0.0.0.0 --port 8000
```

</details>

<details>
<summary><b>🍎 macOS / 🐧 Linux</b></summary>

```bash
# Install Tesseract first: brew install tesseract  |  sudo apt install tesseract-ocr
cd backend
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
cp .env.example .env               # then fill in SUPABASE_URL
uvicorn app.main:app --host 0.0.0.0 --port 8000
```

</details>

`--host 0.0.0.0` makes the server reachable from your phone on the same network. Don't use it on an untrusted network.

### 2. App (in a second terminal)

First copy `app/config/dev.example.json` to `app/config/dev.json`, then run:

```bash
cd app
flutter pub get
flutter run --dart-define-from-file=config/dev.json
```

`config/dev.json` needs three values: `SUPABASE_URL`, `SUPABASE_ANON_KEY` and `BACKEND_URL`. [TODO: confirm these key names against dev.example.json]

> [!CAUTION]
> Never commit `backend/.env` or `app/config/dev.json`. Only the Supabase *anon* key belongs in the app. Keep the service-role key and `ANTHROPIC_API_KEY` on the server.

## Scope and limitations

- **Allergens covered:** [TODO: list the 9 allergens], plus any custom allergens you add.
- **Reference list:** [TODO: say which list they follow, for example the US "Big 9" or the EU 14, or that they follow neither].
- **Label languages:** [TODO: for example "English only"].
- **Known limits:** curved or shiny packaging, small or low-contrast print, labels in several languages, and OCR errors. NutriScan does not interpret cross-contact warnings beyond listing "may contain" statements.
- Always read the full packaging yourself.

## Privacy

**On the phone**
- Label text is normally read on the device with Google ML Kit. Only the text is sent to the NutriScan server.
- Photos stay in the app's private cache and are deleted as soon as you leave the scanner.

**On the NutriScan server**
- If the phone can't read a photo, the photo is sent to the server to be read. The server holds it in memory only and never writes it to disk or cloud storage.

**Optional Claude reader**
- Active only when the server has an `ANTHROPIC_API_KEY`. When it is on, the server sends the photo to Anthropic's Claude API to read the text. NutriScan keeps nothing, but the photo does leave your server and is handled by Anthropic under [Anthropic's commercial terms](https://www.anthropic.com/legal/commercial-terms).
- [TODO: say whether and where the app tells users when this reader is used]

**What is saved**
- Only if you tap *Save scan*: the label text and the result.
- Your allergy profiles: names, selected and custom allergens, and notes.
- All of it lives in your private Supabase tables, locked to your account by Row Level Security.
- [TODO: confirm and state that deleting your account removes all of this]
- Passwords are handled only by Supabase Auth.

## Tech stack

Flutter 3.50+ · Dart 3.14+ · Material 3 · Google Fonts (Poppins, Cormorant Garamond, bundled) · flutter_animate ·
camera · image_picker · image_cropper · supabase_flutter · Google ML Kit (on-device text reading) — Python 3.14+ · FastAPI · OpenCV ·
Tesseract 5+ · Pydantic · optional Anthropic Claude API (server-side text reading) — Supabase Auth, Postgres, Row Level Security.

## Documentation

| Guide | What it covers |
|-------|----------------|
| [docs/SETUP.md](docs/SETUP.md) | Installing tools, creating the Supabase project, configuring and running everything, moving to another computer |
| [docs/TESTING.md](docs/TESTING.md) | Automated tests (Flutter, backend, database) and a manual test checklist for a phone |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | How the parts fit together, the scan pipeline, database design, security and privacy |
| [docs/BUILD_APK.md](docs/BUILD_APK.md) | Building an APK to share, release signing, and what a public release needs |
| [backend/README.md](backend/README.md) | API endpoints and how to extend the allergen dictionary |

## Status

Prototype. [TODO: one line on what is and isn't ready, for example "not yet published to the Play Store"]

## Licence

[TODO: licence name]. See [LICENSE](LICENSE).
