"""Tesseract OCR wrapper.

Tesseract is a separate program (tesseract.exe) that must be installed on the
computer running the backend. pytesseract only calls it.
"""

from __future__ import annotations

import logging
import re
import os
import shutil
from dataclasses import dataclass
from functools import lru_cache

import numpy as np
import pytesseract

from app.services.image_preprocessing import PreprocessResult
from app.services.ocr_correction import correct_text

logger = logging.getLogger(__name__)

WINDOWS_DEFAULT_PATHS = (
    r"C:\Program Files\Tesseract-OCR\tesseract.exe",
    r"C:\Program Files (x86)\Tesseract-OCR\tesseract.exe",
)

# --oem 1: LSTM neural-net engine. --psm 6: treat the image as one uniform block of text,
# which suits ingredient paragraphs. psm 4 (single column of variable-size text) is tried as well.
CONFIGS = ("--oem 1 --psm 6", "--oem 1 --psm 4")


class OcrUnavailableError(Exception):
    """Tesseract is not installed or could not be started."""


class OcrFailedError(Exception):
    """Tesseract ran but failed on this image."""


@dataclass
class OcrResult:
    text: str
    confidence: float  # mean word confidence, 0-100
    word_count: int
    variant: str


def configure_tesseract(cmd: str = "") -> str | None:
    """Point pytesseract at tesseract.exe. Returns the path in use, or None if not found."""
    candidates = [cmd] if cmd else []
    found = shutil.which("tesseract")
    if found:
        candidates.append(found)
    candidates.extend(WINDOWS_DEFAULT_PATHS)
    for candidate in candidates:
        if candidate and os.path.isfile(candidate):
            pytesseract.pytesseract.tesseract_cmd = candidate
            return candidate
    return None


@lru_cache
def tesseract_version() -> str | None:
    try:
        return str(pytesseract.get_tesseract_version())
    except Exception:
        return None


def is_tesseract_available() -> bool:
    return tesseract_version() is not None


def detect_orientation(gray: np.ndarray) -> int:
    """Clockwise rotation (0/90/180/270) needed to make text upright, via Tesseract OSD."""
    info = pytesseract.image_to_osd(gray, config="--psm 0", output_type=pytesseract.Output.DICT)
    if float(info.get("orientation_conf", 0)) < 2.0:
        return 0
    return int(info.get("rotate", 0))


JUNK_LINE_MAX_CONFIDENCE = 45.0  # a junk line must ALSO be mostly non-words to be dropped
_REAL_TOKEN = re.compile(r"^(?:[A-Za-z]*[AEIOUYaeiouy][A-Za-z]*|\d+(?:[.,]\d+)?%?|[A-Za-z]{1,3}\d{2,4}[a-z]?)[,.;:()]*$")


def _is_junk_line(words: list[str], confs: list[float]) -> bool:
    """A line of OCR noise from packaging graphics, barcodes or text cut off at the crop edge:
    low confidence AND mostly tokens that are not words, numbers or additive codes.
    Real ingredient lines (even badly read ones) are kept so the user can correct them."""
    if any("ingred" in w.lower() for w in words):
        return False
    if float(np.mean(confs)) >= JUNK_LINE_MAX_CONFIDENCE:
        return False
    stripped = [w.strip("()[]{},.;:'\"") for w in words]
    real = sum(1 for w in stripped if len(w) >= 2 and _REAL_TOKEN.match(w))
    return real < max(1, len(words)) * 0.5


def _data_to_result(data: dict, variant: str) -> OcrResult:
    """Rebuild text line by line from Tesseract's word-level output and compute confidence.
    Lines of obvious noise are dropped so they neither clutter the text nor drag down confidence."""
    lines: dict[tuple[int, int, int], list[tuple[str, float]]] = {}
    n = len(data.get("text", []))
    for i in range(n):
        word = str(data["text"][i]).strip()
        try:
            conf = float(data["conf"][i])
        except (TypeError, ValueError):
            conf = -1.0
        if not word or conf < 0:
            continue
        key = (int(data["block_num"][i]), int(data["par_num"][i]), int(data["line_num"][i]))
        lines.setdefault(key, []).append((word, conf))

    kept: list[str] = []
    confidences: list[float] = []
    dropped = 0
    for _, entries in sorted(lines.items()):
        words = [w for w, _ in entries]
        confs = [c for _, c in entries]
        if len(lines) > 1 and _is_junk_line(words, confs):
            dropped += 1
            continue
        kept.append(" ".join(words))
        confidences.extend(confs)
    if dropped:
        logger.info("OCR variant %s: dropped %d noise line(s)", variant, dropped)
    text = "\n".join(kept)
    confidence = float(np.mean(confidences)) if confidences else 0.0
    return OcrResult(text=text, confidence=round(confidence, 1), word_count=len(confidences), variant=variant)


def run_ocr(image: np.ndarray, lang: str = "eng", config: str = CONFIGS[0], variant: str = "processed") -> OcrResult:
    try:
        data = pytesseract.image_to_data(image, lang=lang, config=config, output_type=pytesseract.Output.DICT)
    except pytesseract.TesseractNotFoundError as exc:
        raise OcrUnavailableError("Tesseract OCR is not installed on the server.") from exc
    except pytesseract.TesseractError as exc:
        logger.warning("Tesseract failed on variant %s", variant)
        raise OcrFailedError("The text reader could not process this image.") from exc
    return _data_to_result(data, variant)


def _score(result: OcrResult) -> float:
    # Prefer confident readings, but don't let a 2-word high-confidence result beat a full paragraph.
    return result.confidence * min(1.0, result.word_count / 25.0)


GOOD_CONFIDENCE = 85.0


def _good_enough(candidates: list[OcrResult]) -> bool:
    if not candidates:
        return False
    best = max(candidates, key=_score)
    return best.confidence >= GOOD_CONFIDENCE and best.word_count >= 10


def extract_text(pre: PreprocessResult, lang: str = "eng") -> OcrResult:
    """Run OCR on the thresholded and the contrast-enhanced images and keep the better reading."""
    candidates: list[OcrResult] = []
    errors: list[Exception] = []
    for image, name in ((pre.processed, "thresholded"), (pre.enhanced, "enhanced")):
        for config in CONFIGS:
            try:
                candidates.append(run_ocr(image, lang=lang, config=config, variant=f"{name}:{config.split()[-1]}"))
            except OcrUnavailableError:
                raise
            except OcrFailedError as exc:
                errors.append(exc)
            # A strong reading is good enough; skip the slower extra passes.
            if _good_enough(candidates):
                break
        if _good_enough(candidates):
            break
    if not candidates:
        raise OcrFailedError("The text reader could not process this image.")
    best = max(candidates, key=_score)
    text, fixed = correct_text(best.text)
    if fixed:
        logger.info("OCR variant %s: corrected %d misread word(s)", best.variant, fixed)
    return OcrResult(text=text, confidence=best.confidence, word_count=best.word_count, variant=best.variant)
