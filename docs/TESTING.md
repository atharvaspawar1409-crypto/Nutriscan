# Testing guide

NutriScan has three sets of automated tests, plus a manual checklist for a real phone.

## 1. Flutter app

```powershell
cd D:\nutriscan\app
flutter analyze     # static checks: should print "No issues found!"
flutter test        # 38 tests
```

| File | What it checks |
|------|----------------|
| `test/validators_test.dart` | Email, password rules, names, profile names, custom allergens, ingredient text |
| `test/auth_screens_test.dart` | Login and sign-up validation messages, server errors shown in a banner, navigation to sign-up and forgot password |
| `test/profile_screen_test.dart` | Allergen chips toggle, custom allergens and duplicates, required name and allergen, first profile becomes active, duplicate names, switching the active profile, empty state |
| `test/state_views_test.dart` | Loading buttons ignore taps, error view and retry, loading and scan-progress views, every status shows an icon and text |
| `test/models_test.dart` | Parsing the server's analysis, saving to history and loading it again, an unknown status falls back to "check needed" (never green), no label says "safe" |
| `test/scanner_service_test.dart` | Temporary label photos are deleted after a scan, gallery originals are never touched |

The tests use fake services (`test/helpers.dart`), so they need no internet, Supabase or backend.

## 2. Backend

```powershell
cd D:\nutriscan\backend
.\.venv\Scripts\python.exe -m pytest     # 198 tests, about 10 seconds
```

| File | What it checks |
|------|----------------|
| `test_image_validation.py` | Real file type from the first bytes, size limits, corrupt and too-small images, invalid uploads |
| `test_image_quality_and_preprocessing.py` | Blur, dark, glare, no text, small text; large white-on-dark text; each preprocessing step; the original image is never changed |
| `test_ocr_service.py` | OCR result handling, missing Tesseract, picking the best reading; one test runs the **real** Tesseract (skipped if not installed) |
| `test_ingredient_parser.py` | Normalising, finding the ingredients section, brackets, "may contain" and "contains" statements; OCR repairs ("19d:zed" becomes "iodized", "sug r" becomes "sugar", broken brackets) |
| `test_allergen_detector.py` | Exact, synonym, phrase and context matches, ambiguous and fuzzy matches, exclusions ("coconut milk"), "X-free", incomplete OCR, red/yellow/green rules, the wording of the disclaimer |
| `test_api.py` | Every endpoint, login required, the error format, invalid input |

Images from real phone scans that once caused bugs are kept in `backend/tests/fixtures/` as regression tests.

### OCR accuracy benchmark

`backend/tools/ocr_benchmark.py` renders 80 realistic label photos (small print, blur, tilt, curved packs,
glare, low contrast, light-on-dark, whole-pack photos), runs the real OCR pipeline on one CPU thread and
reports the share of words read correctly and the time per photo. `--holdout` uses 8 different labels that
were never used for tuning, with brand names and uncommon words.

```powershell
.\.venv\Scripts\python.exe tools\ocr_benchmark.py            # tuning set
.\.venv\Scripts\python.exe tools\ocr_benchmark.py --holdout  # held-out labels
```

Results on 12 Dec 2026: tuning set 91.7% → 95.2%, held-out labels 85.7% → 88.6%, about 40% less time.

## 3. Database (Supabase)

In the Supabase dashboard, open **SQL Editor → New query**, paste `supabase/tests/database_tests.sql`, and
click **Run**. The script creates two throw-away users and acts as each of them. It checks:

- sign-up creates a profile row and a welcome notification
- profile creation, update and deletion, and duplicate profile names are rejected
- saved scans persist, can't be edited, and survive deleting their profile
- **user isolation**: user B can't see, change, delete or link to user A's profiles, scans or notifications,
  and can't activate A's profile
- logged-out visitors see nothing
- notifications are created only by real events

Everything is rolled back at the end. If all checks pass, the last result says
**ALL DATABASE TESTS PASSED**. If a check fails, the editor stops and shows `FAILED Tn: <reason>`.

## 4. Manual test on a phone

Do this after any big change. Keep the backend running and the phone on the same Wi-Fi.

| # | Step | Expected |
|---|------|----------|
| 1 | Open the app | Splash with logo and mascot, then the login screen (or the dashboard if already logged in) |
| 2 | Sign up with a new email | Message asking you to confirm your email |
| 3 | Tap the link in the email **on the phone** | The app opens and you're logged in |
| 4 | Dashboard | Greets you by first name; shows 0 profiles and 0 scans |
| 5 | Create a profile with Peanuts and Milk, plus a custom allergen | Saved; dashboard shows 1 profile |
| 6 | Scan the ingredient list on a packet | Photo check, then the text-review screen with a "may contain errors" note |
| 7 | Fix any misread words, tap Analyse | Red, amber or green result with reasons |
| 8 | Save the scan | Appears in History and as the dashboard's recent scan; a notification arrives |
| 9 | Close the app fully and reopen it | Still logged in; profile and history still there |
| 10 | Log out, log in again | Same data |
| 11 | Sign up a **second** account | It sees none of the first account's profiles or scans |
| 12 | Turn on aeroplane mode and try to scan | A clear "can't reach" message, no endless spinner |
| 13 | Deny camera permission | A message explaining how to allow it in Settings |
| 14 | Settings → Delete account (type DELETE) | Logged out; the account and all its data are gone |

Results of the 9 December 2026 test on a Redmi phone (Android 16): steps 1–8 and 11 passed. Steps 9–10 and
12–14 still need to be run on a phone. Three OCR problems
were found and fixed: white-on-dark text, a broken "(90%)" bracket, and "sug r". Each one is now an
automated test.
