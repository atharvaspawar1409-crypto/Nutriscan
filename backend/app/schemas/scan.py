"""Request/response models for the scan endpoints."""

from __future__ import annotations

from typing import Literal

from pydantic import BaseModel, Field, field_validator


class QualityIssueOut(BaseModel):
    code: str
    message: str
    tip: str
    severity: Literal["blocking", "warning"]


class ImageQualityOut(BaseModel):
    width: int
    height: int
    blur_score: float
    brightness: float
    contrast: float
    text_regions: int
    median_text_height_px: float | None
    acceptable: bool


class DeviceTextRequest(BaseModel):
    """Text that the phone read on-device (Google ML Kit), sent for clean-up and parsing."""

    text: str = Field(min_length=1, max_length=20000)
    confidence: float | None = Field(default=None, ge=0, le=100,
                                     description="Average on-device recognition confidence (0-100), if known.")
    engine: str = Field(default="mlkit", max_length=40)


class OcrResponse(BaseModel):
    raw_text: str = Field(description="Everything the OCR engine read, line by line.")
    ingredient_text: str = Field(description="The ingredient section found in the text (normalised).")
    confidence: float = Field(ge=0, le=100, description="Average OCR word confidence (0-100).")
    word_count: int
    ingredients_header_found: bool
    likely_incomplete: bool
    quality: ImageQualityOut | None = None
    warnings: list[QualityIssueOut]
    processing_steps: list[str]
    engine: str = Field(default="tesseract", description="Which reader produced the text: claude_vision or tesseract.")
    uncertain_words: list[str] = Field(default_factory=list, description="Words the reader was unsure of; check these first.")
    notice: str = (
        "Text recognition can make mistakes. Please review and correct the text before analysis."
    )


class AnalyzeRequest(BaseModel):
    text: str = Field(min_length=1, max_length=20000, description="Ingredient text (OCR output, possibly edited).")
    allergens: list[str] = Field(min_length=1, max_length=50, description="Allergens in the selected profile.")
    ocr_confidence: float | None = Field(default=None, ge=0, le=100)
    source: Literal["ocr", "manual"] = "ocr"
    product_name: str | None = Field(default=None, max_length=120)

    @field_validator("text")
    @classmethod
    def _text_not_blank(cls, value: str) -> str:
        if not value.strip():
            raise ValueError("Ingredient text cannot be empty.")
        return value

    @field_validator("allergens")
    @classmethod
    def _clean_allergens(cls, values: list[str]) -> list[str]:
        cleaned: list[str] = []
        seen: set[str] = set()
        for v in values:
            item = " ".join(v.split())
            if not item:
                continue
            if len(item) > 60:
                raise ValueError("Each allergen name must be 60 characters or fewer.")
            if item.lower() not in seen:
                seen.add(item.lower())
                cleaned.append(item)
        if not cleaned:
            raise ValueError("Select at least one allergen.")
        return cleaned


class AllergenMatchOut(BaseModel):
    allergen_key: str
    allergen_name: str
    matched_ingredient: str
    matched_term: str
    match_type: Literal["exact", "declaration", "phrase", "synonym", "context", "ambiguous", "fuzzy"]
    certainty: Literal["high", "medium", "low"]
    reason: str
    excerpt: str
    parent_ingredient: str | None = None
    position: tuple[int, int] | None = None


class PrecautionaryStatementOut(BaseModel):
    text: str
    selected_allergens: list[str]
    other_allergens: list[str]
    unclear: bool


class CheckedAllergenOut(BaseModel):
    input: str
    key: str
    name: str
    recognized: bool
    terms_checked: int


class AnalyzeResponse(BaseModel):
    status: Literal["red", "yellow", "green"]
    status_label: str
    summary: str
    disclaimer: str
    detected_count: int
    detected_allergens: list[str]
    detected: list[AllergenMatchOut]
    uncertain: list[AllergenMatchOut]
    precautionary_statements: list[PrecautionaryStatementOut]
    checked_allergens: list[CheckedAllergenOut]
    ingredients: list[str]
    ingredient_text: str
    analyzed_text: str
    header_found: bool
    completeness_issues: list[str]
    warnings: list[str]
    product_name: str | None = None
    dictionary_version: str
