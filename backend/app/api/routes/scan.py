"""Scan endpoints: OCR on an uploaded label photo, and allergen analysis of ingredient text."""

from __future__ import annotations

import logging
import re
from dataclasses import asdict

from fastapi import APIRouter, Depends, File, UploadFile
from fastapi.concurrency import run_in_threadpool

from app.config import Settings, get_settings
from app.core.errors import ApiError
from app.core.security import AuthenticatedUser, get_current_user
from app.schemas.scan import (
    AllergenMatchOut,
    AnalyzeRequest,
    AnalyzeResponse,
    DeviceTextRequest,
    ImageQualityOut,
    OcrResponse,
    QualityIssueOut,
)
from app.services.allergen_detector import AnalysisResult, analyze_text
from app.services.allergen_dictionary import get_dictionary
from app.services.image_preprocessing import preprocess
from app.services.image_quality import assess_quality
from app.services.image_validation import ImageValidationError, decode_image
from app.services.ingredient_parser import parse_label
from app.services.ocr_correction import correct_text, english_words, vocabulary
from app.services.ocr_service import OcrFailedError, OcrUnavailableError, detect_orientation, extract_text
from app.services.vision_reader import VisionUnavailableError, read_label

logger = logging.getLogger(__name__)
router = APIRouter(prefix="/api/scan", tags=["scan"])

ALLOWED_CONTENT_TYPES = {"image/jpeg", "image/jpg", "image/png", "image/webp", "application/octet-stream", None, ""}
MIN_OCR_WORDS = 3
LOW_CONFIDENCE = 60.0


@router.post("/text", response_model=OcrResponse, summary="Clean up label text read on the phone")
async def scan_device_text(
    body: DeviceTextRequest,
    user: AuthenticatedUser = Depends(get_current_user),
) -> OcrResponse:
    """The app reads the photo on the phone (Google ML Kit) and sends only the text here.
    The same misread correction, ingredient parsing and warnings as photo scans are applied."""
    result = await run_in_threadpool(_device_text_pipeline, body)
    logger.info("Device text processed: words=%d confidence=%.0f", result.word_count, result.confidence)
    return result


_WORD = re.compile(r"[A-Za-z]{2,}")


def estimate_confidence(text: str) -> float:
    """Share of words that are real words or food-label terms, as a 0-100 score."""
    words = [w.lower() for w in _WORD.findall(text)]
    if not words:
        return 0.0
    known = vocabulary() | english_words()
    return round(100.0 * sum(w in known for w in words) / len(words), 1)


def _device_text_pipeline(body: DeviceTextRequest) -> OcrResponse:
    raw = "\n".join(line.rstrip() for line in body.text.replace("\r", "").split("\n") if line.strip())
    text, fixed = correct_text(raw)
    word_count = len(text.split())
    if word_count < MIN_OCR_WORDS or len(text.strip()) < 5:
        raise ApiError(422, "no_text",
                       "We couldn't find readable text in this photo. Make sure the ingredient list is in focus and fills the frame.")
    confidence = body.confidence if body.confidence is not None else estimate_confidence(text)
    steps = [f"device_ocr:{body.engine}"] + ([f"corrected_words:{fixed}"] if fixed else [])
    return _build_response(text=text, confidence=confidence, word_count=word_count, quality_out=None,
                           issues=[], steps=steps, engine=body.engine)


async def _read_upload(file: UploadFile, max_bytes: int) -> bytes:
    # Read at most max_bytes + 1 so huge uploads are rejected without loading them fully.
    data = await file.read(max_bytes + 1)
    await file.close()
    return data


def _ocr_pipeline(data: bytes, settings: Settings) -> OcrResponse:
    try:
        image = decode_image(data, settings.max_upload_bytes)
    except ImageValidationError as exc:
        raise ApiError(exc.status_code, exc.code, exc.message)

    quality = assess_quality(image)
    quality_out = ImageQualityOut(
        width=quality.width,
        height=quality.height,
        blur_score=quality.blur_score,
        brightness=quality.brightness,
        contrast=quality.contrast,
        text_regions=quality.text_regions,
        median_text_height_px=quality.median_text_height_px,
        acceptable=quality.acceptable,
    )
    issues = [QualityIssueOut(**asdict(i)) for i in quality.issues]
    if settings.vision_enabled:
        # Claude reads blurry, dark or glossy photos that Tesseract cannot, and reports itself
        # when a photo is unreadable, so quality problems become warnings instead of a rejection.
        issues = [i.model_copy(update={"severity": "warning"}) for i in issues]
    elif not quality.acceptable:
        first = next(i for i in quality.issues if i.severity == "blocking")
        raise ApiError(
            422,
            "image_quality",
            f"{first.message} {first.tip}",
            {"issues": [i.model_dump() for i in issues], "quality": quality_out.model_dump()},
        )

    vision = None
    if settings.vision_enabled:
        try:
            vision = read_label(image, settings.anthropic_api_key, settings.vision_model,
                                effort=settings.vision_effort, timeout=settings.vision_timeout_s)
        except VisionUnavailableError as exc:
            logger.warning("Claude vision unavailable (%s); falling back to Tesseract", exc)
    if vision is not None:
        if vision.legibility == "unreadable" or vision.word_count < MIN_OCR_WORDS or len(vision.text) < 5:
            raise ApiError(
                422,
                "no_text",
                "We couldn't find readable text in this photo. Make sure the ingredient list is in focus and fills the frame.",
                {"quality": quality_out.model_dump()},
            )
        return _build_response(
            text=vision.text, confidence=vision.confidence, word_count=vision.word_count,
            quality_out=quality_out, issues=issues, steps=[f"claude_vision:{vision.model}"],
            engine="claude_vision", uncertain_words=vision.uncertain_words, cut_off=vision.cut_off,
        )

    pre = preprocess(image, orientation_detector=detect_orientation)
    try:
        ocr = extract_text(pre, lang=settings.tesseract_lang)
    except OcrUnavailableError:
        raise ApiError(503, "ocr_unavailable", "Text recognition is not available on the server right now.")
    except OcrFailedError:
        raise ApiError(422, "ocr_failed", "We couldn't read text from this photo. Please retake it with the label in focus.")

    if ocr.word_count < MIN_OCR_WORDS or len(ocr.text.strip()) < 5:
        raise ApiError(
            422,
            "no_text",
            "We couldn't find readable text in this photo. Make sure the ingredient list is in focus and fills the frame.",
            {"quality": quality_out.model_dump()},
        )

    return _build_response(
        text=ocr.text, confidence=ocr.confidence, word_count=ocr.word_count,
        quality_out=quality_out, issues=issues, steps=pre.steps, engine="tesseract",
    )


def _build_response(*, text: str, confidence: float, word_count: int, quality_out: ImageQualityOut | None,
                    issues: list[QualityIssueOut], steps: list[str], engine: str,
                    uncertain_words: list[str] | None = None, cut_off: bool = False) -> OcrResponse:
    uncertain_words = uncertain_words or []
    parsed = parse_label(text)
    warnings = [i for i in issues if i.severity == "warning"]
    if uncertain_words:
        shown = ", ".join(f'"{w}"' for w in uncertain_words[:8])
        warnings.append(QualityIssueOut(
            code="uncertain_words",
            message=f"Some words were hard to read: {shown}.",
            tip="Compare these words with the package and correct them before analysis.",
            severity="warning",
        ))
    if confidence < LOW_CONFIDENCE:
        warnings.append(QualityIssueOut(
            code="low_ocr_confidence",
            message="Some words were hard to read and may be wrong.",
            tip="Check the text carefully and correct any mistakes before analysis.",
            severity="warning",
        ))
    if not parsed.header_found:
        warnings.append(QualityIssueOut(
            code="no_ingredient_header",
            message="We couldn't find the word 'Ingredients' in the photo.",
            tip="Make sure the photo shows the full ingredient list, including its heading.",
            severity="warning",
        ))
    likely_incomplete = cut_off or parsed.ends_abruptly or parsed.unbalanced_brackets or len(parsed.ingredients) < 2
    if likely_incomplete:
        warnings.append(QualityIssueOut(
            code="possibly_incomplete",
            message="The ingredient list may be incomplete.",
            tip="Make sure the whole list is inside the frame, or add the missing text by hand.",
            severity="warning",
        ))

    return OcrResponse(
        raw_text=text,
        ingredient_text=parsed.ingredient_text,
        confidence=confidence,
        word_count=word_count,
        ingredients_header_found=parsed.header_found,
        likely_incomplete=likely_incomplete,
        quality=quality_out,
        warnings=warnings,
        processing_steps=steps,
        engine=engine,
        uncertain_words=uncertain_words,
    )


@router.post("/ocr", response_model=OcrResponse, summary="Read ingredient text from a label photo")
async def scan_ocr(
    file: UploadFile = File(..., description="JPEG, PNG or WebP photo of the ingredient label"),
    user: AuthenticatedUser = Depends(get_current_user),
    settings: Settings = Depends(get_settings),
) -> OcrResponse:
    if file.content_type not in ALLOWED_CONTENT_TYPES:
        raise ApiError(415, "unsupported_file_type", "Please upload a JPEG, PNG or WebP photo of the label.")
    data = await _read_upload(file, settings.max_upload_bytes)
    # The image is processed in memory only and is never written to disk.
    result = await run_in_threadpool(_ocr_pipeline, data, settings)
    logger.info("OCR completed: words=%d confidence=%.0f", result.word_count, result.confidence)
    return result


def to_response(result: AnalysisResult, product_name: str | None) -> AnalyzeResponse:
    return AnalyzeResponse(
        status=result.status,
        status_label=result.status_label,
        summary=result.summary,
        disclaimer=result.disclaimer,
        detected_count=len(result.detected_allergen_names),
        detected_allergens=result.detected_allergen_names,
        detected=[AllergenMatchOut(**asdict(m)) for m in result.detected],
        uncertain=[AllergenMatchOut(**asdict(m)) for m in result.uncertain],
        precautionary_statements=[asdict(p) for p in result.precautionary_statements],
        checked_allergens=[asdict(c) for c in result.checked_allergens],
        ingredients=result.ingredients,
        ingredient_text=result.ingredient_text,
        analyzed_text=result.analyzed_text,
        header_found=result.header_found,
        completeness_issues=result.completeness_issues,
        warnings=result.warnings,
        product_name=product_name,
        dictionary_version=get_dictionary().version,
    )


@router.post("/analyze", response_model=AnalyzeResponse, summary="Check ingredient text against allergens")
async def scan_analyze(
    request: AnalyzeRequest,
    user: AuthenticatedUser = Depends(get_current_user),
) -> AnalyzeResponse:
    result = analyze_text(
        request.text,
        request.allergens,
        ocr_confidence=request.ocr_confidence,
        source=request.source,
    )
    logger.info("Analysis completed: status=%s detected=%d uncertain=%d",
                result.status, len(result.detected), len(result.uncertain))
    return to_response(result, request.product_name)
