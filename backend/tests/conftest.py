"""Shared test helpers: synthetic label images and an authenticated test client."""

from __future__ import annotations

import cv2
import numpy as np
import pytest
from fastapi.testclient import TestClient

from app.config import Settings, get_settings
from app.core.security import AuthenticatedUser, get_current_user
from app.main import app

LABEL_LINES = [
    "INGREDIENTS: WHEAT FLOUR, SUGAR,",
    "PALM OIL, MILK SOLIDS, COCOA,",
    "EMULSIFIER (SOY LECITHIN), SALT,",
    "RAISING AGENT (SODIUM BICARBONATE).",
    "MAY CONTAIN TRACES OF PEANUTS.",
]


def make_label_image(lines: list[str] = LABEL_LINES, scale: float = 1.2, width: int = 1400) -> np.ndarray:
    """White card with crisp black printed text, like a clear photo of a label."""
    line_h = int(48 * scale)
    height = line_h * (len(lines) + 2)
    img = np.full((height, width, 3), 255, dtype=np.uint8)
    for i, line in enumerate(lines):
        cv2.putText(img, line, (40, line_h * (i + 1) + 10), cv2.FONT_HERSHEY_SIMPLEX, scale, (20, 20, 20), 2, cv2.LINE_AA)
    return img


def encode(img: np.ndarray, ext: str = ".png") -> bytes:
    ok, buf = cv2.imencode(ext, img)
    assert ok
    return buf.tobytes()


@pytest.fixture
def label_image() -> np.ndarray:
    return make_label_image()


@pytest.fixture
def client():
    app.dependency_overrides[get_current_user] = lambda: AuthenticatedUser(id="test-user", email="test@example.com")
    with TestClient(app) as c:
        yield c
    app.dependency_overrides.clear()


@pytest.fixture
def anon_client():
    """Client WITHOUT the auth override, with a known test Supabase configuration."""
    settings = Settings(
        supabase_url="https://example.supabase.co",
        supabase_jwt_secret="test-secret-that-is-long-enough-for-hs256-signing",
        _env_file=None,
    )
    app.dependency_overrides[get_settings] = lambda: settings
    with TestClient(app) as c:
        yield c, settings
    app.dependency_overrides.clear()
