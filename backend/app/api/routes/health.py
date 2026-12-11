"""Health check: lets the app (and you) see whether the backend and OCR engine are ready."""

from fastapi import APIRouter, Depends

from app.config import Settings, get_settings
from app.services.allergen_dictionary import get_dictionary
from app.services.ocr_service import tesseract_version

router = APIRouter(tags=["health"])


@router.get("/health", summary="Service health")
async def health(settings: Settings = Depends(get_settings)) -> dict:
    version = tesseract_version()
    return {
        "status": "ok",
        "service": settings.app_name,
        "version": settings.app_version,
        "ocr_available": version is not None,
        "ocr_engine": f"tesseract {version}" if version else None,
        "vision_reader": settings.vision_model if settings.vision_enabled else None,
        "auth_configured": bool(settings.supabase_url),
        "allergen_dictionary_version": get_dictionary().version,
    }
