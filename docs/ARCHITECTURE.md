# Architecture

## The big picture

```
 ┌──────────────── Phone (Flutter app) ────────────────┐
 │  Screens ─► AppState ─► Services                    │
 │                         ├─ AuthService ─────────────┼──► Supabase Auth  (sign-up, login, reset)
 │                         ├─ Allergy/History/Notif. ──┼──► Supabase Postgres (RLS: own rows only)
 │                         └─ ApiService ──────────────┼──► NutriScan backend (FastAPI)
 └─────────────────────────────────────────────────────┘        │ verifies the Supabase login token
                                                                ├─ OpenCV: check + clean the photo
                                                                ├─ Tesseract: read the text
                                                                └─ Parser + allergen engine
```

- **Supabase** stores accounts and the user's own data. The app talks to it directly, using the *publishable*
  key and the user's login. Row Level Security (RLS) makes sure each user only ever reaches their own rows.
- **The backend** does the heavy work a phone can't do well: image clean-up, OCR and allergen analysis. It
  stores nothing. Every request must carry the user's Supabase access token, which the backend checks
  against Supabase's public signing keys (JWKS). It never trusts a user id sent by the app.

## Flutter app (`app/lib`)

| Folder | Responsibility |
|--------|----------------|
| `config/` | Reads `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY` and `API_BASE_URL` from `--dart-define-from-file`. Missing values show a setup screen. |
| `models/` | Plain data classes: user, allergy profile, scan record, analysis result (with `fromMap`/`toMap`). |
| `services/` | All input/output: Supabase auth and tables, backend API calls, camera/gallery/crop. They turn errors into friendly `AppException` messages. |
| `state/` | `AppState` (the user, profiles, scan count, latest scan, unread notifications) shared through `AppScope`. The services are passed in, so tests can swap in fakes. |
| `screens/` | One file per screen: splash, login, sign-up, forgot and reset password, dashboard, profiles, scanner, image preview, OCR review, results, history, alternatives, insights, notifications, settings. |
| `widgets/` | Reusable pieces: buttons, text fields, chips, cards, mascot, logo, loading and empty or error views. |
| `theme/` | Brand colours, typography (Poppins and Cormorant Garamond, bundled, no runtime download), Material 3 theme. |
| `utils/` | Validators and constants (common allergens, limits, timeouts). |

**Navigation and sessions.** `AuthGate` listens to Supabase auth events. With no session it shows Login; with a
session it loads the data and shows the Dashboard. Supabase keeps the session on the device and refreshes it
automatically. If it has expired, the user is sent back to Login. Email confirmation and password reset
links use the deep link `com.nutriscan.nutriscan://login-callback` (PKCE flow).

**Lifecycle safety.** Each `TextEditingController` and `FocusNode` is owned and disposed by the screen that
created it. Every `await` that is followed by UI work checks `mounted`. Every network call has a timeout, so
the user never waits on an endless spinner.

## The scan pipeline

```
 Camera / Gallery ─► Crop & rotate (optional) ─► POST /api/scan/ocr ─► Review & edit text ─► POST /api/scan/analyze ─► Results ─► Save (optional)
```

1. **Validation**: the real file type is read from the first bytes. JPEG, PNG and WebP up to 8 MB are accepted, with at least 200 px on each side.
2. **Quality check** (`image_quality.py`):
   - blur (Laplacian variance), brightness, glare and contrast
   - character-shaped blobs, counted for both dark-on-light and light-on-dark text and both small and large letters
   - tiny text and text cut off at the edges

   Serious problems stop the scan with a tip. Minor ones become warnings.
2a. **On-phone reading** (`app/lib/services/device_ocr_service.dart`): the app first reads the photo on the phone with Google ML Kit text recognition (Latin script, bundled model, free and offline). Lines ML Kit is very unsure of are dropped. If it finds at least 3 words, only the text goes to `POST /api/scan/text`, which runs the misread correction (4b), ingredient parsing and warnings, and returns the same response as a photo scan. The photo is sent to `POST /api/scan/ocr` only when the phone reads nothing useful, when the server finds no text in the phone's reading, or when the server reports a Claude reader in `/health` (more accurate than ML Kit).
2b. **Claude vision reader** (`vision_reader.py`, only when `ANTHROPIC_API_KEY` is set): the photo (scaled to at most 2400 px) goes to the Claude API (`VISION_MODEL`, default `claude-opus-5-5`) with instructions to copy the ingredient list and allergen statements exactly as printed, never correct or complete them, mark unreadable words as `[?]` and list words it is unsure of. The answer is structured JSON. Quality problems such as blur become warnings instead of a rejection, because Claude can read photos Tesseract cannot and says when a photo is unreadable. Unsure words appear as a warning on the review screen. If Claude is unavailable for any reason (no key, network, rate limit, refusal), the server continues with steps 3 to 4b below.
3. **Preprocessing** (`image_preprocessing.py`): grayscale; measure the typical letter height from characters that sit in text lines, then scale so letters are about 38 px tall (Tesseract's sweet spot; capped at 4 MP for speed); orientation check (Tesseract OSD) only when no horizontal text lines are found; deskew, denoising, CLAHE contrast and adaptive threshold (light-on-dark text is inverted first). The original image is never modified.
4. **OCR** (`ocr_service.py`): Tesseract runs on up to two cleaned-up versions with two page layouts, stopping as soon as a reading is confident, and keeps the best result (confidence × words). Low-confidence lines of mostly non-words (packaging graphics) are dropped.
4b. **Misread correction** (`ocr_correction.py`): a word that is neither in the food-label vocabulary (`data/food_lexicon.txt` plus every allergen term) nor a real English word (`data/english_words.txt`, from Tesseract's dictionary) is replaced by the uniquely closest vocabulary word, using an edit distance where typical OCR slips (l/i, c/e, rn/m, a dropped thin letter) cost less. Examples: `lodised` → `iodised`, `Patm` → `Palm`, `vanitta` → `vanilla`. Real words ("Pearl millet") and ties are left alone.
5. **The user reviews and edits the text.** OCR is never assumed to be correct.
6. **Parsing** (`ingredient_parser.py`):
   - normalises the text
   - repairs common OCR slips, but only when the result is an exact known word: `S0Y` → `soy`, `19d:zed` → `iodized`, `sug r` → `sugar`, `(90%|` → `(90%)`
   - finds the "Ingredients:" section
   - separates "may contain…" and "Contains:" statements
   - splits the ingredients, linking sub-ingredients to their parent: `chocolate (sugar, milk solids)`
7. **Detection** (`allergen_detector.py` and `data/allergen_dictionary.json`):
   - **Red**: exact, phrase, synonym or context matches, or allergens named in a "Contains:" declaration.
   - **Yellow**: ambiguous ingredients ("cereal extract" could be wheat), careful fuzzy matches of possible misreadings, incomplete text (low OCR confidence, unbalanced brackets, abrupt endings, garbled text), and unclear precautionary statements.
   - **Green**: only when the text was read successfully and nothing matched. It always comes with the disclaimer.

   Each match gives the allergen, the matched ingredient, the reason, the match type, the certainty and the
   original text excerpt.

## Database (`supabase/migrations`)

| Table | Contents | Who can access it |
|-------|----------|-------------------|
| `profiles` | `id` (= auth user id), `full_name`, timestamps | The owner: read, insert, update |
| `allergy_profiles` | name, `allergens text[]`, notes, `is_active`, timestamps | The owner: full access. Names are unique per user; one active profile per user. |
| `scan_history` | product name, extracted text, detected allergens, `scan_result`, full `analysis` (jsonb), OCR confidence, profile name snapshot | The owner: read, insert, delete. No edits. |
| `notifications` | type, title, body, `read_at` | The owner can read them, mark them read and delete them. Only triggers can create them. |
| `products` | verified product records for alternatives, with source and verification date | Read-only for logged-in users. Empty by default. |

- **Foreign keys** cascade from `auth.users`, so deleting an account removes all of its data.
- **Indexes** cover each user's lists, sorted by date and filtered by result.
- **Functions:**
  - `set_active_allergy_profile(uuid)` switches the active profile atomically.
  - `delete_my_account()` permanently deletes the calling user.
- **Triggers** create the profile row on sign-up and create notifications only for real events.

## Security and privacy

- **Secrets.** No secret is in the app or in Git. The app only has the publishable key, which is designed to be public and protected by RLS. The backend needs only `SUPABASE_URL`, because it verifies tokens with Supabase's public keys. `backend/.env`, `app/config/dev.json` and `android/key.properties` are git-ignored. The service-role key is never used.
- **Authentication.** The backend checks each token's signature, expiry, audience (`authenticated`) and issuer. All scan endpoints require a valid login.
- **Uploads.** File type, size and resolution are checked, and the image is decoded safely in memory. Errors never reveal internal details.
- **Label photos.** The server processes them in memory and discards them when the request ends. They are never written to disk, to Supabase Storage or to any public storage. When `ANTHROPIC_API_KEY` is set, the photo is also sent over HTTPS to Anthropic's Claude API, which returns the transcription; NutriScan stores nothing from that call. On the phone, they stay in the app's private cache and are deleted when the user leaves the scanner. Gallery originals are never touched.
- **Saved data.** Only the extracted text and the analysis are saved, and only when the user taps *Save scan*. The user can delete scans one at a time, clear the whole history, or delete the account and everything in it.
- **Network.** Debug builds may use plain `http://` to reach a backend on the local Wi-Fi. That is allowed only in the debug manifest. Release builds require HTTPS.

## Honest limitations

- OCR can misread text, especially on curved, glossy or crumpled packs. The review step and the yellow status exist for this reason.
- The allergen dictionary is a reference list for label reading, not a complete medical database.
- Safe Alternatives shows nothing until a verified product source is connected (the `products` table and `ProductService`). This is deliberate, so the app never invents products.
- The backend must be reachable from the phone. For use outside your home Wi-Fi it must be hosted with HTTPS (see `BUILD_APK.md`).
