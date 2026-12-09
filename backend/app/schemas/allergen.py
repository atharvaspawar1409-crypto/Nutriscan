"""Request/response models for the allergen dictionary endpoints."""

from __future__ import annotations

from pydantic import BaseModel, Field

from app.schemas.scan import AllergenMatchOut


class AllergenInfo(BaseModel):
    key: str
    name: str
    common: bool
    description: str
    example_terms: list[str]
    term_count: int


class AllergenListResponse(BaseModel):
    version: str
    allergens: list[AllergenInfo]
    disclaimer: str = (
        "This dictionary is a reference list for label scanning, not an exhaustive medical database."
    )


class AllergenCheckRequest(BaseModel):
    terms: list[str] = Field(min_length=1, max_length=100, description="Ingredient names to check.")
    allergens: list[str] | None = Field(
        default=None, max_length=50, description="Only check these allergens. Omit to check all."
    )


class TermCheckResult(BaseModel):
    term: str
    matches: list[AllergenMatchOut]


class AllergenCheckResponse(BaseModel):
    results: list[TermCheckResult]
