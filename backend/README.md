# NutriScan Backend (FastAPI)

The backend receives a photo of an ingredient label, cleans it up with **OpenCV**, reads the text with
**Tesseract OCR**, and checks ingredient text against a user's allergy profile.

It never stores label images: photos are processed in memory and discarded when the request ends.

## What you need

| Tool | Why | Check |
|------|-----|-------|
| Python 3.12+ (tested on 3.14) | runs the server | `py --version` |
| Tesseract OCR 5 | reads text from images | `& "C:\Program Files\Tesseract-OCR\tesseract.exe" --version` |

## First-time setup (Windows PowerShell)

```powershell
cd D:\nutriscan\backend
py -3 -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
Copy-Item .env.example .env   # then open .env and fill in SUPABASE_URL
```

## Run the server

```powershell
cd D:\nutriscan\backend
.\.venv\Scripts\python.exe -m uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload
```

* Health check: <http://localhost:8000/health>
* Interactive API docs: <http://localhost:8000/docs>

`--host 0.0.0.0` lets a phone on the same Wi-Fi reach the server at `http://<this-PC's-IP>:8000`.
Windows Firewall may ask once whether to allow Python on private networks.

## Run the tests

```powershell
cd D:\nutriscan\backend
.\.venv\Scripts\python.exe -m pytest
```

The test marked `tesseract` uses the real OCR engine and is skipped automatically if Tesseract is not installed.

## API

All `/api/*` endpoints except `GET /api/allergens` require the user's Supabase access token:
`Authorization: Bearer <access_token>`. The server verifies the token's signature, expiry, audience and
issuer, and takes the user id from it. It never trusts a user id sent by the app.

| Method | Path | Purpose |
|--------|------|---------|
| GET | `/health` | Server status, OCR availability |
| POST | `/api/scan/ocr` | Multipart upload `file` (JPEG/PNG/WebP, max 8 MB) → quality report + extracted text |
| POST | `/api/scan/analyze` | `{text, allergens[], ocr_confidence?, source?, product_name?}` → red/yellow/green analysis |
| GET | `/api/allergens` | Allergens supported by the dictionary |
| POST | `/api/allergens/check` | `{terms[], allergens?[]}` → which allergens each term may indicate |

Errors always look like `{"error": {"code": "...", "message": "...", "details": ...}}`, where `message` is safe
to show to users.

## How the analysis works

1. **Image validation** (`services/image_validation.py`): checks the real file type from its first bytes,
   the size, and the resolution.
2. **Quality checks** (`services/image_quality.py`): blur, darkness, glare, contrast, tiny text, cut-off labels and
   "no text". Serious problems stop the scan with a tip ("Hold the phone steady…").
3. **Preprocessing** (`services/image_preprocessing.py`): orientation fix, grayscale, upscaling, deskew,
   noise reduction, contrast enhancement (CLAHE), adaptive thresholding. Each step is a separate function.
4. **OCR** (`services/ocr_service.py`): Tesseract runs on two versions of the image and keeps the best reading.
5. **Parsing** (`services/ingredient_parser.py`): normalises text, fixes safe OCR slips (`S0Y` → `soy`),
   finds the ingredient section, separates "may contain" statements and "Contains:" declarations, and splits
   ingredients while remembering sub-ingredients in brackets.
6. **Detection** (`services/allergen_detector.py`): exact, phrase, synonym, context and declaration matches
   (RED); ambiguous ingredients and possible OCR misspellings (YELLOW); precautionary statements are listed
   separately and never counted as confirmed ingredients. GREEN only appears when the text was read
   successfully and nothing was found, and it always includes the "does not guarantee" disclaimer.

## Extending the allergen dictionary

Edit `app/data/allergen_dictionary.json`. Each allergen has:

* `terms`: words that definitely indicate the allergen (`whey`, `casein`, `tahini`)
* `ambiguous`: words that *may* contain it, each with a `reason` and optional `unless` phrases
* `exclusions`: look-alike phrases that do **not** indicate it (`coconut milk`, `cocoa butter`)
* `aliases`: what users might type when choosing the allergen (`dairy`, `groundnut`)

Run the tests after editing. The dictionary is a reference list for label scanning, not a medical database.
