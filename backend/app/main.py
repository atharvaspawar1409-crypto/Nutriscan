"""NutriScan API entry point.

Run locally (from the backend folder, with the virtual environment active):
    uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload
"""

import logging

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app.api.routes import allergens, alternatives, health, scan
from app.config import get_settings
from app.core.errors import register_error_handlers
from app.services.allergen_dictionary import get_dictionary
from app.services.ocr_service import configure_tesseract


def create_app() -> FastAPI:
    settings = get_settings()
    logging.basicConfig(
        level=settings.log_level.upper(),
        format="%(asctime)s %(levelname)s %(name)s: %(message)s",
    )
    tesseract_path = configure_tesseract(settings.tesseract_cmd)
    if tesseract_path is None:
        logging.getLogger(__name__).warning("Tesseract OCR not found; /api/scan/ocr will return 503")
    get_dictionary()  # fail fast if the dictionary file is invalid

    app = FastAPI(
        title=settings.app_name,
        version=settings.app_version,
        description="OCR and allergen analysis API for the NutriScan app.",
        docs_url="/docs" if settings.environment != "production" else None,
        redoc_url=None,
    )
    if settings.cors_origin_list:
        app.add_middleware(
            CORSMiddleware,
            allow_origins=settings.cors_origin_list,
            allow_methods=["GET", "POST"],
            allow_headers=["Authorization", "Content-Type"],
        )
    register_error_handlers(app)
    app.include_router(health.router)
    app.include_router(scan.router)
    app.include_router(allergens.router)
    app.include_router(alternatives.router)
    return app


app = create_app()
