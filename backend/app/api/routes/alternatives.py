"""Safe alternatives search (real products from Open Food Facts)."""

from __future__ import annotations

from dataclasses import asdict

from fastapi import APIRouter, Depends, Query
from fastapi.concurrency import run_in_threadpool

from app.core.errors import ApiError
from app.core.security import AuthenticatedUser, get_current_user
from app.schemas.alternatives import AlternativeOut, AlternativesResponse
from app.services.product_lookup import ProductLookupError, find_alternatives

router = APIRouter(prefix="/api/alternatives", tags=["alternatives"])

NOTE = ("Products come from Open Food Facts, a free crowd-sourced database. Each one passed NutriScan's "
        "allergen check of its listed ingredients, but records can be out of date and recipes change. "
        "Always check the packaging before you buy or eat.")


@router.get("", response_model=AlternativesResponse, summary="Find products without the given allergens")
async def search_alternatives(
    q: str = Query(..., min_length=2, max_length=80, description="Product type, e.g. 'biscuits'"),
    allergens: str = Query("", max_length=500, description="Comma-separated allergens to avoid"),
    user: AuthenticatedUser = Depends(get_current_user),
) -> AlternativesResponse:
    wanted = [a for a in allergens.split(",") if a.strip()][:30]
    try:
        result = await run_in_threadpool(find_alternatives, q, wanted)
    except ProductLookupError as exc:
        raise ApiError(502, "product_lookup_failed",
                       "The product database couldn't be reached. Please try again in a moment.") from exc
    return AlternativesResponse(
        query=result.query,
        checked_count=result.checked_count,
        alternatives=[AlternativeOut(**asdict(a)) for a in result.alternatives],
        note=NOTE,
    )
