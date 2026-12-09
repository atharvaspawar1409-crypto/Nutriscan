import time

import cv2
import jwt
import pytest

from app.api.routes import scan as scan_route
from app.services.ocr_service import OcrResult, OcrUnavailableError
from tests.conftest import encode


# ------------------------------------------------------------------ health & dictionary

def test_health(client):
    body = client.get("/health").json()
    assert body["status"] == "ok"
    assert "ocr_available" in body
    assert "supabase" not in str(body).lower() or "secret" not in str(body).lower()


def test_list_allergens_is_public(client):
    body = client.get("/api/allergens").json()
    keys = {a["key"] for a in body["allergens"]}
    assert {"milk", "peanuts", "sesame"} <= keys
    assert "not an exhaustive medical database" in body["disclaimer"]


def test_check_endpoint(client):
    res = client.post("/api/allergens/check", json={"terms": ["casein", "rice"], "allergens": ["milk"]})
    assert res.status_code == 200
    results = res.json()["results"]
    assert results[0]["matches"][0]["allergen_key"] == "milk"
    assert results[1]["matches"] == []


# ------------------------------------------------------------------ analyze

def test_analyze_red(client):
    res = client.post("/api/scan/analyze", json={
        "text": "Ingredients: wheat flour, whey powder, sugar. May contain peanuts.",
        "allergens": ["milk", "peanuts"],
        "product_name": "Biscuits",
    })
    assert res.status_code == 200
    body = res.json()
    assert body["status"] == "red"
    assert body["status_label"] == "Potential allergen detected"
    assert body["detected_count"] == 1
    assert body["detected"][0]["matched_ingredient"] == "whey powder"
    assert body["precautionary_statements"][0]["selected_allergens"] == ["Peanuts"]
    assert body["product_name"] == "Biscuits"


def test_analyze_green_has_disclaimer(client):
    body = client.post("/api/scan/analyze", json={
        "text": "Ingredients: rice, salt, sunflower oil", "allergens": ["milk"],
    }).json()
    assert body["status"] == "green"
    assert "does not guarantee" in body["disclaimer"]


@pytest.mark.parametrize("payload", [
    {"text": "", "allergens": ["milk"]},
    {"text": "   ", "allergens": ["milk"]},
    {"text": "rice", "allergens": []},
    {"text": "rice", "allergens": ["  "]},
    {"text": "rice", "allergens": ["milk"], "ocr_confidence": 150},
    {"allergens": ["milk"]},
])
def test_analyze_validation_errors(client, payload):
    res = client.post("/api/scan/analyze", json=payload)
    assert res.status_code == 422
    assert res.json()["error"]["code"] == "invalid_request"


# ------------------------------------------------------------------ OCR endpoint

def test_ocr_success_with_mocked_engine(client, label_image, monkeypatch):
    text = "INGREDIENTS: WHEAT FLOUR, SUGAR, MILK SOLIDS, SALT.\nMAY CONTAIN PEANUTS."
    monkeypatch.setattr(scan_route, "extract_text", lambda pre, lang: OcrResult(text, 88.0, 10, "thresholded:6"))
    monkeypatch.setattr(scan_route, "detect_orientation", lambda gray: 0)
    res = client.post("/api/scan/ocr", files={"file": ("label.png", encode(label_image), "image/png")})
    assert res.status_code == 200, res.text
    body = res.json()
    assert body["raw_text"] == text
    assert body["ingredient_text"].startswith("wheat flour")
    assert body["ingredients_header_found"] is True
    assert body["confidence"] == 88.0
    assert "review" in body["notice"]
    assert "adaptive_threshold" in body["processing_steps"]


def test_ocr_low_confidence_warns(client, label_image, monkeypatch):
    monkeypatch.setattr(scan_route, "extract_text",
                        lambda pre, lang: OcrResult("rice, sa1t, sugr, oil", 42.0, 4, "x"))
    monkeypatch.setattr(scan_route, "detect_orientation", lambda gray: 0)
    body = client.post("/api/scan/ocr", files={"file": ("l.png", encode(label_image), "image/png")}).json()
    codes = {w["code"] for w in body["warnings"]}
    assert {"low_ocr_confidence", "no_ingredient_header"} <= codes


def test_ocr_rejects_blurry_photo(client, label_image):
    blurry = cv2.GaussianBlur(label_image, (0, 0), 9)
    res = client.post("/api/scan/ocr", files={"file": ("l.jpg", encode(blurry, ".jpg"), "image/jpeg")})
    assert res.status_code == 422
    err = res.json()["error"]
    assert err["code"] == "image_quality"
    assert any(i["code"] == "too_blurry" for i in err["details"]["issues"])


def test_ocr_rejects_non_image(client):
    res = client.post("/api/scan/ocr", files={"file": ("a.pdf", b"%PDF-1.4 hello", "application/pdf")})
    assert res.status_code == 415
    res2 = client.post("/api/scan/ocr", files={"file": ("a.png", b"not really a png", "image/png")})
    assert res2.status_code == 415


def test_ocr_rejects_oversized_upload(client, label_image, monkeypatch):
    from app.config import get_settings

    monkeypatch.setattr(get_settings(), "max_upload_mb", 0.001)
    res = client.post("/api/scan/ocr", files={"file": ("l.png", encode(label_image), "image/png")})
    assert res.status_code == 413
    assert res.json()["error"]["code"] == "file_too_large"


def test_ocr_no_text(client, label_image, monkeypatch):
    monkeypatch.setattr(scan_route, "extract_text", lambda pre, lang: OcrResult("", 0.0, 0, "x"))
    monkeypatch.setattr(scan_route, "detect_orientation", lambda gray: 0)
    res = client.post("/api/scan/ocr", files={"file": ("l.png", encode(label_image), "image/png")})
    assert res.status_code == 422
    assert res.json()["error"]["code"] == "no_text"


def test_ocr_engine_missing_returns_503(client, label_image, monkeypatch):
    def unavailable(pre, lang):
        raise OcrUnavailableError()

    monkeypatch.setattr(scan_route, "extract_text", unavailable)
    monkeypatch.setattr(scan_route, "detect_orientation", lambda gray: 0)
    res = client.post("/api/scan/ocr", files={"file": ("l.png", encode(label_image), "image/png")})
    assert res.status_code == 503
    assert res.json()["error"]["code"] == "ocr_unavailable"


# ------------------------------------------------------------------ authentication

def _token(settings, **overrides):
    claims = {
        "sub": "user-123",
        "email": "person@example.com",
        "aud": "authenticated",
        "iss": settings.supabase_issuer,
        "exp": int(time.time()) + 600,
        "role": "authenticated",
    }
    claims.update(overrides)
    return jwt.encode(claims, settings.supabase_jwt_secret, algorithm="HS256")


ANALYZE = {"text": "Ingredients: rice, salt", "allergens": ["milk"]}


def test_missing_token_is_rejected(anon_client):
    client, _ = anon_client
    res = client.post("/api/scan/analyze", json=ANALYZE)
    assert res.status_code == 401
    assert res.json()["error"]["code"] == "not_authenticated"


def test_valid_token_is_accepted(anon_client):
    client, settings = anon_client
    res = client.post("/api/scan/analyze", json=ANALYZE, headers={"Authorization": f"Bearer {_token(settings)}"})
    assert res.status_code == 200


@pytest.mark.parametrize("overrides, code", [
    ({"exp": int(time.time()) - 10}, "session_expired"),
    ({"aud": "anon"}, "invalid_token"),
    ({"iss": "https://evil.example.com/auth/v1"}, "invalid_token"),
])
def test_bad_tokens_are_rejected(anon_client, overrides, code):
    client, settings = anon_client
    res = client.post("/api/scan/analyze", json=ANALYZE,
                      headers={"Authorization": f"Bearer {_token(settings, **overrides)}"})
    assert res.status_code == 401
    assert res.json()["error"]["code"] == code


def test_token_signed_with_wrong_key_is_rejected(anon_client):
    client, settings = anon_client
    forged = jwt.encode({"sub": "x", "aud": "authenticated", "iss": settings.supabase_issuer,
                         "exp": int(time.time()) + 600}, "a-completely-different-secret-value-123456", algorithm="HS256")
    res = client.post("/api/scan/analyze", json=ANALYZE, headers={"Authorization": f"Bearer {forged}"})
    assert res.status_code == 401


def test_garbage_token_is_rejected(anon_client):
    client, _ = anon_client
    res = client.post("/api/scan/analyze", json=ANALYZE, headers={"Authorization": "Bearer not.a.jwt"})
    assert res.status_code == 401


def test_unconfigured_auth_returns_503():
    from fastapi.testclient import TestClient

    from app.config import Settings, get_settings
    from app.main import app

    app.dependency_overrides[get_settings] = lambda: Settings(supabase_url="", _env_file=None)
    try:
        res = TestClient(app).post("/api/scan/analyze", json=ANALYZE, headers={"Authorization": "Bearer x.y.z"})
        assert res.status_code == 503
        assert res.json()["error"]["code"] == "auth_not_configured"
    finally:
        app.dependency_overrides.clear()
