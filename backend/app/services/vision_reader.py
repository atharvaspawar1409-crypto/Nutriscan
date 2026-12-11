"""Read label text with Claude's vision (state-of-the-art OCR), with Tesseract as the fallback.

Only used when ANTHROPIC_API_KEY is set on the server. The photo is sent to the Claude API to
be read and is not stored by NutriScan. Claude is asked to transcribe exactly what is printed,
never to correct or complete it, and to flag words it is unsure of, so the user can check
them in the review step.
"""

from __future__ import annotations

import base64
import json
import logging
from dataclasses import dataclass, field

import cv2
import numpy as np

logger = logging.getLogger(__name__)

MAX_LONG_SIDE = 2400  # enough detail for small print; larger images are scaled down
JPEG_QUALITY = 90

SYSTEM_PROMPT = (
    "You are an exact transcriber of food packaging labels for an allergy app. People with food "
    "allergies rely on your transcription, so accuracy matters more than anything else. Copy text "
    "character by character as printed. Never fix spelling, never fill in words you cannot see, and "
    "never add ingredients that are not printed."
)

INSTRUCTIONS = """Transcribe the text of this food label photo.

Include, in reading order:
- the ingredient list, including its heading (for example "Ingredients:"),
- allergen statements ("Contains ...", "Allergen information ...", "May contain ...", "Made in a facility that ...").
Skip nutrition tables, addresses, barcodes, marketing slogans and cooking instructions.
If the photo has no ingredient list, transcribe all the readable text instead.

Rules:
- Keep the printed spelling, capitals, punctuation, brackets, percentages and additive codes (e.g. INS 322, E471) exactly.
- Keep the printed line breaks.
- If a word is hard to read, write your best reading and also list it in uncertain_words.
- If a word cannot be read at all, write [?] in its place.
- The label may be curved, tilted, upside down, glossy or partly cut off; read what is visible."""

OUTPUT_SCHEMA = {
    "type": "object",
    "properties": {
        "text": {"type": "string", "description": "The transcription, with line breaks."},
        "found_ingredient_list": {"type": "boolean"},
        "legibility": {"type": "string", "enum": ["clear", "partly_unclear", "unreadable"]},
        "uncertain_words": {"type": "array", "items": {"type": "string"}},
        "cut_off": {"type": "boolean", "description": "True if the ingredient list continues outside the photo."},
    },
    "required": ["text", "found_ingredient_list", "legibility", "uncertain_words", "cut_off"],
    "additionalProperties": False,
}


class VisionUnavailableError(Exception):
    """Claude could not be used for this photo; the caller falls back to Tesseract."""


@dataclass
class VisionResult:
    text: str
    confidence: float
    word_count: int
    legibility: str
    found_ingredient_list: bool
    cut_off: bool
    uncertain_words: list[str] = field(default_factory=list)
    model: str = ""


def encode_for_vision(image: np.ndarray) -> str:
    """JPEG + base64, scaled so the long side is at most MAX_LONG_SIDE."""
    h, w = image.shape[:2]
    scale = min(1.0, MAX_LONG_SIDE / max(h, w))
    if scale < 1.0:
        image = cv2.resize(image, (int(w * scale), int(h * scale)), interpolation=cv2.INTER_AREA)
    ok, buf = cv2.imencode(".jpg", image, [cv2.IMWRITE_JPEG_QUALITY, JPEG_QUALITY])
    if not ok:
        raise VisionUnavailableError("could not encode image")
    return base64.standard_b64encode(buf.tobytes()).decode("ascii")


def _confidence(legibility: str, uncertain: int, words: int) -> float:
    base = {"clear": 97.0, "partly_unclear": 80.0, "unreadable": 25.0}.get(legibility, 60.0)
    if words:
        base -= 40.0 * min(1.0, uncertain / words)
    return round(max(0.0, min(100.0, base)), 1)


def read_label(image: np.ndarray, api_key: str, model: str, effort: str = "low",
               timeout: float = 45.0, client=None) -> VisionResult:
    """Transcribe the label with Claude. Raises VisionUnavailableError on any failure."""
    import anthropic  # imported here so the server runs without it when the feature is off

    if client is None:
        client = anthropic.Anthropic(api_key=api_key, timeout=timeout, max_retries=1)
    data = encode_for_vision(image)
    try:
        response = client.beta.messages.create(
            model=model,
            max_tokens=8000,
            betas=["server-side-fallback-2026-07-01"],
            fallbacks="default",  # if this model declines, Anthropic retries on its recommended model
            system=SYSTEM_PROMPT,
            output_config={"effort": effort, "format": {"type": "json_schema", "schema": OUTPUT_SCHEMA}},
            messages=[{
                "role": "user",
                "content": [
                    {"type": "image", "source": {"type": "base64", "media_type": "image/jpeg", "data": data}},
                    {"type": "text", "text": INSTRUCTIONS},
                ],
            }],
        )
    except anthropic.AuthenticationError as exc:
        logger.error("Claude vision: the API key was rejected")
        raise VisionUnavailableError("authentication") from exc
    except anthropic.RateLimitError as exc:
        logger.warning("Claude vision: rate limited")
        raise VisionUnavailableError("rate_limited") from exc
    except anthropic.APIStatusError as exc:
        logger.warning("Claude vision: API error %s (request %s)", exc.status_code, getattr(exc, "request_id", None))
        raise VisionUnavailableError("api_error") from exc
    except anthropic.APIConnectionError as exc:
        logger.warning("Claude vision: could not connect (%s)", type(exc).__name__)
        raise VisionUnavailableError("connection") from exc

    if response.stop_reason == "refusal":
        logger.warning("Claude vision: declined (%s)", getattr(response.stop_details, "category", None))
        raise VisionUnavailableError("refusal")
    if response.stop_reason == "max_tokens":
        raise VisionUnavailableError("too_long")
    text_block = next((b for b in response.content if b.type == "text"), None)
    if text_block is None:
        raise VisionUnavailableError("empty")
    try:
        out = json.loads(text_block.text)
    except ValueError as exc:
        raise VisionUnavailableError("bad_json") from exc

    text = str(out.get("text", "")).strip()
    uncertain = [str(w) for w in out.get("uncertain_words") or []][:50]
    words = len(text.split())
    legibility = str(out.get("legibility", "partly_unclear"))
    return VisionResult(
        text=text,
        confidence=_confidence(legibility, len(uncertain) + text.count("[?]"), words),
        word_count=words,
        legibility=legibility,
        found_ingredient_list=bool(out.get("found_ingredient_list")),
        cut_off=bool(out.get("cut_off")),
        uncertain_words=uncertain,
        model=getattr(response, "model", model),
    )
