"""Claude vision reader: request shape, parsing, failure handling, and the scan route fallback."""

from __future__ import annotations

import json
from types import SimpleNamespace

import anthropic
import cv2
import httpx
import pytest

from app.api.routes import scan as scan_route
from app.config import Settings, get_settings
from app.main import app
from app.services import vision_reader
from app.services.ocr_service import OcrResult
from app.services.vision_reader import VisionResult, VisionUnavailableError, read_label
from tests.conftest import encode


class FakeMessages:
    def __init__(self, response=None, error=None):
        self.response, self.error, self.calls = response, error, []

    def create(self, **kwargs):
        self.calls.append(kwargs)
        if self.error:
            raise self.error
        return self.response


def fake_client(response=None, error=None):
    msgs = FakeMessages(response, error)
    return SimpleNamespace(beta=SimpleNamespace(messages=msgs)), msgs


def response_with(payload: dict, stop_reason="end_turn"):
    return SimpleNamespace(
        stop_reason=stop_reason,
        stop_details=None,
        model="claude-opus-5-5",
        content=[SimpleNamespace(type="thinking", thinking=""),
                 SimpleNamespace(type="text", text=json.dumps(payload))],
    )


GOOD = {
    "text": "Ingredients: Wheat Flour, Sugar, Milk Solids (5%),\nSoy Lecithin (INS 322).\nMay contain peanuts.",
    "found_ingredient_list": True,
    "legibility": "clear",
    "uncertain_words": [],
    "cut_off": False,
}


def test_read_label_sends_image_and_parses_result(label_image):
    client, msgs = fake_client(response_with(GOOD))
    result = read_label(label_image, "key", "claude-opus-5-5", client=client)
    assert result.text == GOOD["text"]
    assert result.legibility == "clear" and result.confidence >= 95
    call = msgs.calls[0]
    assert call["model"] == "claude-opus-5-5"
    assert call["fallbacks"] == "default"
    assert call["output_config"]["format"]["type"] == "json_schema"
    image_block = call["messages"][0]["content"][0]
    assert image_block["type"] == "image" and image_block["source"]["media_type"] == "image/jpeg"


def test_uncertain_words_lower_confidence(label_image):
    payload = dict(GOOD, legibility="partly_unclear", uncertain_words=["Lecithin", "INS"])
    client, _ = fake_client(response_with(payload))
    result = read_label(label_image, "key", "m", client=client)
    assert result.uncertain_words == ["Lecithin", "INS"]
    assert result.confidence < 80


def test_large_photo_is_scaled_down(label_image):
    big = cv2.resize(label_image, (6000, 2000))
    data = vision_reader.encode_for_vision(big)
    import base64
    import numpy as np
    decoded = cv2.imdecode(np.frombuffer(base64.b64decode(data), np.uint8), cv2.IMREAD_COLOR)
    assert max(decoded.shape[:2]) == vision_reader.MAX_LONG_SIDE


@pytest.mark.parametrize("stop_reason", ["refusal", "max_tokens"])
def test_unusable_stop_reasons_raise(label_image, stop_reason):
    client, _ = fake_client(response_with(GOOD, stop_reason=stop_reason))
    with pytest.raises(VisionUnavailableError):
        read_label(label_image, "key", "m", client=client)


def test_api_errors_raise_unavailable(label_image):
    req = httpx.Request("POST", "https://api.anthropic.com/v1/messages")
    err = anthropic.AuthenticationError("bad key", response=httpx.Response(401, request=req), body=None)
    client, _ = fake_client(error=err)
    with pytest.raises(VisionUnavailableError):
        read_label(label_image, "key", "m", client=client)
    client, _ = fake_client(error=anthropic.APIConnectionError(request=req))
    with pytest.raises(VisionUnavailableError):
        read_label(label_image, "key", "m", client=client)


# ------------------------------------------------------------------ scan route

@pytest.fixture
def vision_settings():
    settings = Settings(anthropic_api_key="test-key", _env_file=None)
    app.dependency_overrides[get_settings] = lambda: settings
    yield settings


def _post(client, img, ext=".png", mime="image/png"):
    return client.post("/api/scan/ocr", files={"file": ("l" + ext, encode(img, ext), mime)})


def test_route_uses_claude_when_configured(client, vision_settings, label_image, monkeypatch):
    monkeypatch.setattr(scan_route, "read_label", lambda img, key, model, **kw: VisionResult(
        text=GOOD["text"], confidence=97.0, word_count=14, legibility="clear",
        found_ingredient_list=True, cut_off=False, uncertain_words=["Lecithin"], model="claude-opus-5-5"))
    monkeypatch.setattr(scan_route, "extract_text", lambda *a, **k: pytest.fail("Tesseract should not run"))
    res = _post(client, label_image)
    assert res.status_code == 200, res.text
    body = res.json()
    assert body["engine"] == "claude_vision"
    assert body["raw_text"] == GOOD["text"]
    assert body["uncertain_words"] == ["Lecithin"]
    assert body["ingredient_text"].startswith("wheat flour")
    assert any(w["code"] == "uncertain_words" for w in body["warnings"])


def test_route_falls_back_to_tesseract(client, vision_settings, label_image, monkeypatch):
    def fail(*a, **k):
        raise VisionUnavailableError("connection")
    monkeypatch.setattr(scan_route, "read_label", fail)
    monkeypatch.setattr(scan_route, "detect_orientation", lambda gray: 0)
    monkeypatch.setattr(scan_route, "extract_text",
                        lambda pre, lang: OcrResult("INGREDIENTS: RICE, SALT, SUGAR.", 90.0, 4, "x"))
    body = _post(client, label_image).json()
    assert body["engine"] == "tesseract"
    assert body["raw_text"] == "INGREDIENTS: RICE, SALT, SUGAR."


def test_route_blurry_photo_goes_to_claude(client, vision_settings, label_image, monkeypatch):
    monkeypatch.setattr(scan_route, "read_label", lambda img, key, model, **kw: VisionResult(
        text=GOOD["text"], confidence=80.0, word_count=14, legibility="partly_unclear",
        found_ingredient_list=True, cut_off=True, model="m"))
    blurry = cv2.GaussianBlur(label_image, (0, 0), 9)
    res = _post(client, blurry, ".jpg", "image/jpeg")
    assert res.status_code == 200, res.text
    body = res.json()
    assert any(w["code"] == "too_blurry" for w in body["warnings"])
    assert body["likely_incomplete"] is True


def test_route_unreadable_photo_is_rejected(client, vision_settings, label_image, monkeypatch):
    monkeypatch.setattr(scan_route, "read_label", lambda img, key, model, **kw: VisionResult(
        text="", confidence=25.0, word_count=0, legibility="unreadable",
        found_ingredient_list=False, cut_off=False, model="m"))
    res = _post(client, label_image)
    assert res.status_code == 422
    assert res.json()["error"]["code"] == "no_text"
