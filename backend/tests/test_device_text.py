"""POST /api/scan/text: text read on the phone (ML Kit) is cleaned up and parsed like a photo scan."""

from __future__ import annotations

from app.api.routes.scan import estimate_confidence


def test_device_text_is_parsed(client):
    text = "NET WT 200g\nIngredients: Wheat Flour, Sugar, Palm Oil,\nMilk Solids, Soy Lecithin.\nMay contain peanuts."
    res = client.post("/api/scan/text", json={"text": text, "confidence": 91.5})
    assert res.status_code == 200, res.text
    body = res.json()
    assert body["engine"] == "mlkit"
    assert body["confidence"] == 91.5
    assert body["ingredients_header_found"] is True
    assert body["ingredient_text"].startswith("wheat flour")
    assert body["quality"] is None
    assert body["processing_steps"][0] == "device_ocr:mlkit"


def test_device_text_misreads_are_corrected(client):
    body = client.post("/api/scan/text", json={"text": "Ingredients: Patm oil, lodised salt, sugar, rice."}).json()
    assert "Palm" in body["raw_text"] and "iodised" in body["raw_text"]


def test_confidence_estimated_when_missing(client):
    body = client.post("/api/scan/text", json={"text": "Ingredients: rice, salt, sugar, oil"}).json()
    assert body["confidence"] > 90
    assert estimate_confidence("xq zzv qqk wwp") < 30


def test_too_little_text_is_rejected(client):
    res = client.post("/api/scan/text", json={"text": "ok"})
    assert res.status_code == 422
    assert res.json()["error"]["code"] == "no_text"


def test_requires_login(anon_client):
    c, _ = anon_client
    assert c.post("/api/scan/text", json={"text": "Ingredients: rice, salt"}).status_code == 401
