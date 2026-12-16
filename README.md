# NutriScan

**Know What's Inside. Choose With Confidence.**

![Platform](https://img.shields.io/badge/Platform-Android-3DDC84?logo=android&logoColor=white)
![Not a medical device](https://img.shields.io/badge/Not_a_medical_device-reading_aid_only-orange)
![Flutter](https://img.shields.io/badge/Flutter-3.50%2B-02569B?logo=flutter&logoColor=white)
![Python](https://img.shields.io/badge/Python-3.14%2B-3776AB?logo=python&logoColor=white)
![FastAPI](https://img.shields.io/badge/FastAPI-009688?logo=fastapi&logoColor=white)
![Supabase](https://img.shields.io/badge/Supabase-3ECF8E?logo=supabase&logoColor=white)
![Licence](https://img.shields.io/badge/Licence-MIT-blue)

NutriScan is an Android app that helps people with food allergies read packaged-food labels. You photograph
the ingredient list, check the text the app reads, and NutriScan compares it with the allergens in your
allergy profile. It shows a clear result with the reason for every match.

> NutriScan is a reading aid, not a medical device. It never says a product is "safe". A green result means
> only that *no selected allergen was found in the readable text*. Always check the full packaging.

| Result | Meaning |
|--------|---------|
| 🔴 **Potential allergen detected** | A selected allergen or one of its other names appears in the ingredients. |
| 🟡 **Manual verification required** | Something is unclear: an ambiguous ingredient, unreadable text, or an unclear "may contain" statement. |
| 🟢 **No selected allergen detected** | The readable text was analysed and nothing matched. This does not guarantee the product is allergen-free. |

## What's in this repository

```
nutriscan/
├── app/          Flutter app (Android first, iOS-ready structure)
├── backend/      FastAPI server: OpenCV image clean-up, Tesseract OCR, allergen engine
├── supabase/     Database migration (tables, security rules) and database tests
└── docs/         Setup, testing, architecture and APK build guides
```

## Features

- **Accounts.** Sign up, email confirmation, log in, password reset, staying logged in, log out and account deletion (Supabase Auth).
- **Allergy profiles.** Several profiles (for example "Me", "Mum"), 9 common allergens as chips, your own custom allergens, notes, and one active profile.
- **Scanner.** Live camera with a guide frame, flash, gallery upload, crop and rotate.
- **Photo checks.** [On the phone / On the server], blur, darkness, glare, tiny text, cut-off labels and "no text" are caught *before* reading, with a tip to fix each one.
- **Text reading (OCR).** The phone reads the label with Google ML Kit. If it can't, the server cleans up the image (OpenCV) and reads it with Tesseract. [An optional Claude reader can be enabled on the server.] You can edit the text before analysis, because OCR makes mistakes.
- **Allergen engine.** Exact, phrase, synonym and context matches, careful fuzzy matching and ambiguous terms. "May contain" statements are listed separately.
- **Results.** A status shown by colour, icon *and* text, an explanation for each match, a "check these yourself" list and the full ingredient list.
- **History.** Saved scans with search, result and date filters, details, deleting one scan and clearing all.
- **Safe alternatives.** Shows only verified product records. The product database is empty by default, so you see an honest "not available yet" message, never invented products.
- **Nutrition insights.** General, educational label-reading guides. These are not medical advice.
- **Notifications.** In-app notices for account, profile and saved-scan events.
  
## Quick start

New to Flutter or Python? Follow **[docs/SETUP.md](docs/SETUP.md)** step by step. In short:

```powershell
# 1. Backend
cd backend
py -3 -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
Copy-Item .env.example .env        # then fill in SUPABASE_URL
.\.venv\Scripts\python.exe -m uvicorn app.main:app --host 0.0.0.0 --port 8000

# 2. App (in a second terminal)
cd app
Copy-Item config\dev.example.json config\dev.json   # then fill in the three values
flutter pub get
flutter run --dart-define-from-file=config/dev.json
```

## Documentation

| Guide | What it covers |
|-------|----------------|
| [docs/SETUP.md](docs/SETUP.md) | Installing tools, creating the Supabase project, configuring and running everything, moving to another computer |
| [docs/TESTING.md](docs/TESTING.md) | Automated tests (Flutter, backend, database) and a manual test checklist for a phone |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | How the parts fit together, the scan pipeline, database design, security and privacy |
| [docs/BUILD_APK.md](docs/BUILD_APK.md) | Building an APK to share, release signing, and what a public release needs |
| [backend/README.md](backend/README.md) | API endpoints and how to extend the allergen dictionary |

## Privacy

**On the phone**
- Label text is normally read on the device with Google ML Kit. Only the text is sent to the NutriScan server.
- Photos stay in the app's private cache and are deleted as soon as you leave the scanner.

**On the NutriScan server**
- If the phone can't read a photo, the photo is sent to the server to be read. The server holds it in memory only and never writes it to disk or cloud storage.

**Optional Claude reader**
- Active only when the server has an `ANTHROPIC_API_KEY`. When it is on, the server sends the photo to Anthropic's Claude API to read the text. NutriScan keeps nothing, but the photo does leave your server and is handled by Anthropic under [Anthropic's data-handling terms](LINK).
- [Say here whether and where the app tells users about this.]

**What is saved**
- Only if you tap *Save scan*: the label text and the result.
- Your allergy profiles (names, selected and custom allergens, notes).
- All of it lives in your private Supabase tables, locked to your account by Row Level Security.
- Deleting your account removes [all of it, confirm].
- Passwords are handled only by Supabase Auth.

## Tech stack

Flutter 3.50 · Dart 3.14 · Material 3 · Google Fonts (Poppins, Cormorant Garamond, bundled) · flutter_animate ·
camera · image_picker · image_cropper · supabase_flutter — Python 3.14 · FastAPI · OpenCV · Tesseract 5 ·
Pydantic — Supabase Auth, Postgres, Row Level Security.


