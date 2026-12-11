"""OpenCV preprocessing pipeline that turns a label photo into an OCR-friendly image.

Each step is a small, separate function so it can be tested and tuned on its own.
The original image is never modified: every step works on a copy.

Pipeline:
    1. orientation correction (90/180/270 degrees, optional detector)
    2. grayscale conversion
    3. resize / upscale to a size Tesseract reads well
    4. small-angle deskew
    5. noise reduction
    6. contrast enhancement (CLAHE)
    7. adaptive thresholding (black text on white)
"""

from __future__ import annotations

from dataclasses import dataclass, field
from typing import Callable

import cv2
import numpy as np

TARGET_MIN_WIDTH = 1600
TARGET_MAX_WIDTH = 3000
MAX_UPSCALE = 3.0

# Tesseract's LSTM reads best when a typical letter is about this tall (pixels). Photos are
# scaled so the measured letter height lands here, instead of scaling by image width only.
TARGET_LETTER_HEIGHT = 38.0
MAX_TEXT_UPSCALE = 4.0
MAX_OCR_PIXELS = 4_000_000
# With this many letters already found in horizontal lines the photo is upright (or upside
# down, which is rare), so the slow orientation check is skipped.
UPRIGHT_LETTERS = 30  # keeps the slow steps (denoise, OCR) affordable on a small server

# A function that receives a grayscale image and returns clockwise rotation
# (0, 90, 180, 270) needed to make the text upright. Tesseract OSD provides one.
OrientationDetector = Callable[[np.ndarray], int]


@dataclass
class PreprocessResult:
    original: np.ndarray
    oriented: np.ndarray
    gray: np.ndarray
    enhanced: np.ndarray
    processed: np.ndarray
    rotation_applied: int = 0
    skew_corrected: float = 0.0
    scale: float = 1.0
    steps: list[str] = field(default_factory=list)


def to_grayscale(image: np.ndarray) -> np.ndarray:
    if image.ndim == 2:
        return image.copy()
    return cv2.cvtColor(image, cv2.COLOR_BGR2GRAY)


def rotate_right_angle(image: np.ndarray, degrees_clockwise: int) -> np.ndarray:
    degrees = degrees_clockwise % 360
    if degrees == 90:
        return cv2.rotate(image, cv2.ROTATE_90_CLOCKWISE)
    if degrees == 180:
        return cv2.rotate(image, cv2.ROTATE_180)
    if degrees == 270:
        return cv2.rotate(image, cv2.ROTATE_90_COUNTERCLOCKWISE)
    return image.copy()


def correct_orientation(image: np.ndarray, detector: OrientationDetector | None) -> tuple[np.ndarray, int]:
    if detector is None:
        return image.copy(), 0
    try:
        rotation = int(detector(to_grayscale(image))) % 360
    except Exception:  # orientation detection is best-effort
        return image.copy(), 0
    if rotation not in (90, 180, 270):
        return image.copy(), 0
    return rotate_right_angle(image, rotation), rotation


def _line_letter_heights(gray: np.ndarray, dark_text: bool, block: int) -> np.ndarray:
    """Heights of blobs that sit in a text line: a similar-sized neighbour on each side.
    This ignores logos, shapes, specks and big headline letters that would skew the size."""
    mode = cv2.THRESH_BINARY_INV if dark_text else cv2.THRESH_BINARY
    binary = cv2.adaptiveThreshold(gray, 255, cv2.ADAPTIVE_THRESH_MEAN_C, mode, block, 12 if dark_text else -12)
    _, _, stats, _ = cv2.connectedComponentsWithStats(binary, connectivity=8)
    st = stats[1:]
    keep = (st[:, 3] >= 5) & (st[:, 3] < gray.shape[0] * 0.3) & (st[:, 2] < st[:, 3] * 3) & (st[:, 4] >= 8)
    st = st[keep].astype(float)
    if len(st) < 3 or len(st) > 20000:
        return np.array([])
    x, y, w, h = st[:, 0], st[:, 1], st[:, 2], st[:, 3]
    cy = y + h / 2
    good = np.zeros(len(st), dtype=bool)
    for i in range(len(st)):
        near = (np.abs(cy - cy[i]) < 0.5 * h[i]) & (h > 0.6 * h[i]) & (h < 1.6 * h[i])
        gap = np.maximum(x - (x[i] + w[i]), x[i] - (x + w))
        near &= gap < 2.0 * h[i]
        near[i] = False
        good[i] = near.sum() >= 2
    return h[good]


def estimate_letter_height(gray: np.ndarray) -> float | None:
    """Typical height (pixels) of the letters in the main text, or None if unclear."""
    return letter_stats(gray)[0]


def letter_stats(gray: np.ndarray) -> tuple[float | None, int]:
    """(typical letter height in pixels or None, number of letters found sitting in horizontal lines)."""
    scale = 1.0
    small = gray
    if gray.shape[1] > 1600:
        scale = 1600 / gray.shape[1]
        small = cv2.resize(gray, None, fx=scale, fy=scale, interpolation=cv2.INTER_AREA)
    best = np.array([])
    for dark_text in (True, False):
        for block in sorted({25, max(25, (small.shape[1] // 12) | 1)}):
            heights = _line_letter_heights(small, dark_text, block)
            if len(heights) > len(best):
                best = heights
    if len(best) < 8:
        return None, len(best)
    return float(np.median(best)) / scale, len(best)


def resize_for_ocr(gray: np.ndarray, letter_height: float | None = None) -> tuple[np.ndarray, float]:
    width = gray.shape[1]
    if letter_height:
        scale = min(MAX_TEXT_UPSCALE, max(0.25, TARGET_LETTER_HEIGHT / letter_height))
        pixels = gray.shape[0] * gray.shape[1] * scale * scale
        if pixels > MAX_OCR_PIXELS:
            scale *= (MAX_OCR_PIXELS / pixels) ** 0.5
        if 0.9 <= scale <= 1.1:
            return gray.copy(), 1.0
        interp = cv2.INTER_CUBIC if scale > 1 else cv2.INTER_AREA
        size = (max(1, int(round(width * scale))), max(1, int(round(gray.shape[0] * scale))))
        return cv2.resize(gray, size, interpolation=interp), scale
    if width < TARGET_MIN_WIDTH:
        scale = min(MAX_UPSCALE, TARGET_MIN_WIDTH / width)
        interp = cv2.INTER_CUBIC
    elif width > TARGET_MAX_WIDTH:
        scale = TARGET_MAX_WIDTH / width
        interp = cv2.INTER_AREA
    else:
        return gray.copy(), 1.0
    size = (int(round(width * scale)), int(round(gray.shape[0] * scale)))
    return cv2.resize(gray, size, interpolation=interp), scale


def estimate_skew(gray: np.ndarray) -> float:
    """Estimate small text skew in degrees (positive = rotate counter-clockwise to fix)."""
    binary = cv2.threshold(gray, 0, 255, cv2.THRESH_BINARY_INV + cv2.THRESH_OTSU)[1]
    # Join letters into text lines so the line direction dominates.
    kernel = cv2.getStructuringElement(cv2.MORPH_RECT, (max(15, gray.shape[1] // 60), 3))
    joined = cv2.morphologyEx(binary, cv2.MORPH_CLOSE, kernel)
    contours, _ = cv2.findContours(joined, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
    angles: list[float] = []
    weights: list[float] = []
    for contour in contours:
        (_, _), (w, h), angle = cv2.minAreaRect(contour)
        if w < 1 or h < 1:
            continue
        long_side, short_side = max(w, h), min(w, h)
        if long_side < gray.shape[1] * 0.08 or long_side / short_side < 3:
            continue
        if w < h:
            angle = angle - 90
        # OpenCV versions report minAreaRect angles in different ranges; fold into (-45, 45].
        while angle > 45:
            angle -= 90
        while angle <= -45:
            angle += 90
        angles.append(angle)
        weights.append(long_side)
    if not angles:
        return 0.0
    return float(np.average(angles, weights=weights))


def deskew(gray: np.ndarray, min_angle: float = 0.5, max_angle: float = 15.0) -> tuple[np.ndarray, float]:
    angle = estimate_skew(gray)
    if abs(angle) < min_angle or abs(angle) > max_angle:
        return gray.copy(), 0.0
    h, w = gray.shape[:2]
    matrix = cv2.getRotationMatrix2D((w / 2, h / 2), angle, 1.0)
    rotated = cv2.warpAffine(gray, matrix, (w, h), flags=cv2.INTER_CUBIC, borderMode=cv2.BORDER_REPLICATE)
    return rotated, angle


def reduce_noise(gray: np.ndarray) -> np.ndarray:
    # Non-local means keeps letter edges sharp while removing camera grain.
    return cv2.fastNlMeansDenoising(gray, None, h=7, templateWindowSize=7, searchWindowSize=21)


def enhance_contrast(gray: np.ndarray) -> np.ndarray:
    clahe = cv2.createCLAHE(clipLimit=2.0, tileGridSize=(8, 8))
    return clahe.apply(gray)


def adaptive_threshold(gray: np.ndarray) -> np.ndarray:
    # Tesseract expects dark text on a light background. Light-on-dark labels are inverted first.
    if is_light_text_on_dark(gray):
        gray = cv2.bitwise_not(gray)
    block = 31 if gray.shape[1] >= 1000 else 21
    return cv2.adaptiveThreshold(gray, 255, cv2.ADAPTIVE_THRESH_GAUSSIAN_C, cv2.THRESH_BINARY, block, 15)


def is_light_text_on_dark(gray: np.ndarray) -> bool:
    """True when the background (the most common tone) is dark."""
    otsu = cv2.threshold(gray, 0, 255, cv2.THRESH_BINARY + cv2.THRESH_OTSU)[1]
    return float(np.mean(otsu)) < 110


def preprocess(image: np.ndarray, orientation_detector: OrientationDetector | None = None) -> PreprocessResult:
    original = image.copy()
    steps: list[str] = ["validated"]

    gray = to_grayscale(original)
    steps.append("grayscale")
    letter_height, line_letters = letter_stats(gray)

    rotation = 0
    oriented = original
    if line_letters < UPRIGHT_LETTERS:
        oriented, rotation = correct_orientation(original, orientation_detector)
        if rotation:
            steps.append(f"rotated_{rotation}")
            gray = to_grayscale(oriented)
            letter_height, _ = letter_stats(gray)

    resized, scale = resize_for_ocr(gray, letter_height)
    if scale != 1.0:
        steps.append("upscaled" if scale > 1 else "downscaled")

    straight, skew = deskew(resized)
    if skew:
        steps.append("deskewed")

    denoised = reduce_noise(straight)
    steps.append("denoised")

    enhanced = enhance_contrast(denoised)
    steps.append("contrast_enhanced")

    processed = adaptive_threshold(enhanced)
    steps.append("adaptive_threshold")

    return PreprocessResult(
        original=original,
        oriented=oriented,
        gray=gray,
        enhanced=enhanced,
        processed=processed,
        rotation_applied=rotation,
        skew_corrected=round(skew, 2),
        scale=round(scale, 3),
        steps=steps,
    )
