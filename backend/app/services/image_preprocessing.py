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


def resize_for_ocr(gray: np.ndarray) -> tuple[np.ndarray, float]:
    width = gray.shape[1]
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

    oriented, rotation = correct_orientation(original, orientation_detector)
    if rotation:
        steps.append(f"rotated_{rotation}")

    gray = to_grayscale(oriented)
    steps.append("grayscale")

    resized, scale = resize_for_ocr(gray)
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
