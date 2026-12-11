from pathlib import Path

import cv2
import numpy as np
import pytest

from app.services import image_preprocessing as ip
from app.services import ocr_service
from app.services.image_quality import assess_quality
from tests.conftest import make_label_image


def codes(report):
    return {i.code for i in report.issues}


def test_clear_label_is_acceptable(label_image):
    report = assess_quality(label_image)
    assert report.acceptable, report.issues
    assert report.text_regions >= 15


def test_blurry_label_is_blocked(label_image):
    blurry = cv2.GaussianBlur(label_image, (0, 0), 9)
    report = assess_quality(blurry)
    assert not report.acceptable
    assert "too_blurry" in codes(report)


def test_dark_photo_is_blocked(label_image):
    dark = (label_image * 0.12).astype(np.uint8)
    report = assess_quality(dark)
    assert "too_dark" in codes(report)
    assert not report.acceptable


def test_blank_photo_has_no_text():
    blank = np.full((900, 1200, 3), 200, dtype=np.uint8)
    blank += np.random.default_rng(0).integers(0, 3, blank.shape, dtype=np.uint8)
    report = assess_quality(blank)
    assert not report.acceptable
    assert codes(report) & {"no_text_found", "low_contrast"}


def test_small_text_warns():
    # A large photo where the printed letters are only a few pixels tall.
    canvas = np.full((1200, 3000, 3), 255, dtype=np.uint8)
    for row in range(40):
        cv2.putText(canvas, "INGREDIENTS WHEAT FLOUR SUGAR MILK SOLIDS SALT COCOA " * 3, (10, 25 + row * 28),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.35, (0, 0, 0), 1, cv2.LINE_AA)
    report = assess_quality(canvas)
    assert "text_too_small" in codes(report), report


def test_preprocess_keeps_original_untouched(label_image):
    before = label_image.copy()
    result = ip.preprocess(label_image)
    assert np.array_equal(label_image, before)
    assert np.array_equal(result.original, before)
    assert result.processed.ndim == 2
    assert set(np.unique(result.processed)) <= {0, 255}
    assert result.steps[:2] == ["validated", "grayscale"]
    assert "adaptive_threshold" in result.steps


def test_small_image_is_upscaled():
    img = make_label_image(width=800, scale=0.7)
    result = ip.preprocess(img)
    assert result.scale > 1
    assert result.processed.shape[1] >= 1600


def test_light_text_on_dark_is_inverted(label_image):
    inverted = cv2.bitwise_not(label_image)
    result = ip.preprocess(inverted)
    # Output should be mostly white background with dark text, like the normal label.
    assert result.processed.mean() > 127


def test_orientation_detector_is_used_for_sideways_photos(label_image):
    sideways = cv2.rotate(label_image, cv2.ROTATE_90_COUNTERCLOCKWISE)
    result = ip.preprocess(sideways, orientation_detector=lambda gray: 90)
    assert result.rotation_applied == 90
    assert result.oriented.shape[:2] == label_image.shape[:2]


def test_orientation_detector_failure_is_ignored(label_image):
    def broken(_):
        raise RuntimeError("osd failed")

    result = ip.preprocess(label_image, orientation_detector=broken)
    assert result.rotation_applied == 0


def test_deskew_straightens_rotated_text(label_image):
    gray = ip.to_grayscale(label_image)
    h, w = gray.shape
    tilted = cv2.warpAffine(gray, cv2.getRotationMatrix2D((w / 2, h / 2), 5, 1.0), (w, h),
                            borderValue=255)
    fixed, corrected = ip.deskew(tilted)
    assert abs(corrected) > 3, corrected
    assert abs(ip.estimate_skew(fixed)) < 1.0
    assert abs(ip.estimate_skew(gray)) < 1.0


# --- Regression: big white "WHEAT" on a dark package (real phone photo, 2026-12-09) ---

FIXTURES = Path(__file__).parent / "fixtures"


def _big_light_on_dark(word: str = "WHEAT") -> np.ndarray:
    """Dark package with one huge light word, the way a front-of-pack allergen callout looks."""
    img = np.full((600, 1200, 3), 35, dtype=np.uint8)
    cv2.putText(img, word, (60, 330), cv2.FONT_HERSHEY_SIMPLEX, 7, (235, 235, 240), 22, cv2.LINE_AA)
    rng = np.random.default_rng(1)
    noise = rng.integers(0, 25, img.shape, dtype=np.uint8)  # sensor grain / dust specks
    return cv2.add(img, noise)


def test_large_light_text_on_dark_is_accepted():
    report = assess_quality(_big_light_on_dark())
    codes = [i.code for i in report.issues]
    assert report.acceptable, codes
    assert "no_text_found" not in codes
    assert "text_too_small" not in codes  # noise specks must not outvote the real letters


def test_short_text_warns_instead_of_blocking():
    report = assess_quality(_big_light_on_dark("SOY"))
    assert report.acceptable
    assert "little_text" in [i.code for i in report.warnings] or report.text_regions >= 15


def test_real_photo_of_white_wheat_on_dark_is_accepted():
    img = cv2.imread(str(FIXTURES / "wheat_light_on_dark.jpg"))
    assert img is not None
    report = assess_quality(img)
    assert report.acceptable, [i.code for i in report.issues]


@pytest.mark.tesseract
def test_real_photo_of_white_wheat_on_dark_is_read():
    ocr_service.configure_tesseract()
    if not ocr_service.is_tesseract_available():
        pytest.skip("Tesseract is not installed")
    img = cv2.imread(str(FIXTURES / "wheat_light_on_dark.jpg"))
    result = ocr_service.extract_text(ip.preprocess(img))
    assert "WHEAT" in result.text.upper()

# --- Letter-size based scaling (2026-12-12) ---

def test_letter_height_is_measured_from_text_lines(label_image):
    from app.services.image_preprocessing import estimate_letter_height, to_grayscale
    import cv2 as _cv2
    gray = to_grayscale(label_image)
    h = estimate_letter_height(gray)
    assert h is not None
    half = _cv2.resize(gray, None, fx=0.5, fy=0.5, interpolation=_cv2.INTER_AREA)
    h2 = estimate_letter_height(half)
    assert h2 == pytest.approx(h / 2, rel=0.25)


def test_small_text_is_scaled_up_to_a_readable_size(label_image):
    from app.services.image_preprocessing import TARGET_LETTER_HEIGHT, estimate_letter_height, preprocess, to_grayscale
    import cv2 as _cv2
    small = _cv2.resize(label_image, None, fx=0.4, fy=0.4, interpolation=_cv2.INTER_AREA)
    result = preprocess(small)
    assert result.scale > 1
    after = estimate_letter_height(result.enhanced)
    assert after == pytest.approx(TARGET_LETTER_HEIGHT, rel=0.35)


def test_upright_text_skips_the_orientation_check(label_image):
    from app.services.image_preprocessing import preprocess
    calls = []
    preprocess(label_image, orientation_detector=lambda g: calls.append(1) or 0)
    assert calls == []
