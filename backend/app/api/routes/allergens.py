"""Allergen dictionary endpoints."""

from __future__ import annotations

from dataclasses import asdict

from fastapi import APIRouter, Depends

from app.core.security import AuthenticatedUser, get_current_user
from app.schemas.allergen import (
    AllergenCheckRequest,
    AllergenCheckResponse,
    AllergenInfo,
    AllergenListResponse,
    TermCheckResult,
)
from app.schemas.scan import AllergenMatchOut
from app.services.allergen_detector import check_terms
from app.services.allergen_dictionary import get_dictionary

router = APIRouter(prefix="/api/allergens", tags=["allergens"])


@router.get("", response_model=AllergenListResponse, summary="List supported allergens")
async def list_allergens() -> AllergenListResponse:
    dictionary = get_dictionary()
    items = [
        AllergenInfo(
            key=a.key,
            name=a.name,
            common=a.common,
            description=a.description,
            example_terms=sorted(a.terms, key=len)[:8],
            term_count=len(a.terms),
        )
        for a in dictionary.allergens.values()
    ]
    return AllergenListResponse(version=dictionary.version, allergens=items)


@router.post("/check", response_model=AllergenCheckResponse, summary="Check individual ingredient names")
async def check_allergens(
    request: AllergenCheckRequest,
    user: AuthenticatedUser = Depends(get_current_user),
) -> AllergenCheckResponse:
    results = check_terms(request.terms, request.allergens)
    return AllergenCheckResponse(
        results=[
            TermCheckResult(term=term, matches=[AllergenMatchOut(**asdict(m)) for m in matches])
            for term, matches in results
        ]
    )
