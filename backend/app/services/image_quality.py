"""Image quality checks that run BEFORE OCR.

Each check returns an issue with a user-friendly tip. "blocking" issues stop the
scan (the user is asked to retake the photo); "warning" issues are shown to the
user but processing continues.

All thresholds are measured on a copy resized to a fixed width, so the scores do
not depend on the phone's camera resolution.
"""

from __future__ import annotations

from dataclasses import dataclass, field
from typing import Literal

import cv2
import numpy as np

ANALYSIS_WIDTH = 1000
TEXT_ANALYSIS_MAX_WIDTH = 2000  # text is measured at higher resolution so small print is not lost

# Thresholds (tuned on typical phone photos of printed labels).
BLUR_BLOCKING = 25.0
BLUR_WARNING = 80.0
DARK_BLOCKING = 45.0
DARK_WARNING = 80.0
BRIGHT_BLOCKING = 235.0
LOW_CONTRAST_BLOCKING = 12.0
LOW_CONTRAST_WARNING = 25.0
MIN_TEXT_COMPONENTS = 15  # fewer than this: probably not a full ingredient list (warning)
MIN_TEXT_BLOCKING = 3  # fewer than this: no readable text at all (blocking)
SMALL_TEXT_PX = 9  # median character height in the ORIGINAL image
EDGE_TEXT_RATIO = 0.18


@dataclass
class QualityIssue:
    code: str
    message: str
    tip: str
    severity: Literal["blocking", "warning"]


@dataclass
class QualityReport:
    width: int
    height: int
    blur_score: float
    brightness: float
    contrast: float
    text_regions: int
    median_text_height_px: float | None
    issues: list[QualityIssue] = field(default_factory=list)

    @property
    def acceptable(self) -> bool:
        return not any(i.severity == "blocking" for i in self.issues)

    @property
    def warnings(self) -> list[QualityIssue]:
        return [i for i in self.issues if i.severity == "warning"]


def _to_gray(image: np.ndarray) -> np.ndarray:
    return image if image.ndim == 2 else cv2.cvtColor(image, cv2.COLOR_BGR2GRAY)


def _resize_to_width(gray: np.ndarray, width: int) -> tuple[np.ndarray, float]:
    scale = width / gray.shape[1]
    interp = cv2.INTER_AREA if scale < 1 else cv2.INTER_CUBIC
    return cv2.resize(gray, (width, max(1, int(gray.shape[0] * scale))), interpolation=interp), scale


def blur_score(gray: np.ndarray) -> float:
    """Variance of the Laplacian: low values mean few sharp edges (a blurry photo)."""
    return float(cv2.Laplacian(gray, cv2.CV_64F).var())


def _components(gray: np.ndarray, block: int, dark_text: bool) -> list[tuple[int, int, int, int]]:
    """Character-shaped blobs for one text polarity (dark-on-light or light-on-dark)."""
    mode = cv2.THRESH_BINARY_INV if dark_text else cv2.THRESH_BINARY
    c = 15 if dark_text else -15
    binary = cv2.adaptiveThreshold(gray, 255, cv2.ADAPTIVE_THRESH_MEAN_C, mode, block, c)
    count, _, stats, _ = cv2.connectedComponentsWithStats(binary, connectivity=8)
    img_h = gray.shape[0]
    boxes: list[tuple[int, int, int, int]] = []
    for i in range(1, count):
        x, y, w, h, area = stats[i]
        if h < 3 or h > img_h * 0.6 or area < 6:  # big headline letters can fill half the frame
            continue
        if w > h * 4 or w < 1:
            continue
        fill = area / float(w * h)
        if fill < 0.08 or fill > 0.95:
            continue
        boxes.append((int(x), int(y), int(w), int(h)))
    return boxes


def find_text_components(gray: np.ndarray) -> list[tuple[int, int, int, int]]:
    """Return bounding boxes (x, y, w, h) of blobs that are shaped like printed characters.

    Labels can have dark text on a light background or light text on a dark one, and
    letters can be small or very large, so several window sizes and both polarities are
    tried and the reading that finds the most characters wins.
    """
    width = gray.shape[1]
    big_block = max(25, (width // 12) | 1)  # odd window wide enough for large, bold letters
    best: list[tuple[int, int, int, int]] = []
    for block in sorted({25, big_block}):
        for dark_text in (True, False):
            boxes = _components(gray, block, dark_text)
            if len(boxes) > len(best):
                best = boxes
    return best


def _area_weighted_median_height(boxes: list[tuple[int, int, int, int]]) -> float:
    """Typical character height, weighted by blob area so that a few real letters are not
    outvoted by many tiny specks of background noise (dust, glare, sensor grain)."""
    ordered = sorted(boxes, key=lambda b: b[3])
    weights = np.array([b[2] * b[3] for b in ordered], dtype=float)
    cumulative = np.cumsum(weights)
    index = int(np.searchsorted(cumulative, cumulative[-1] / 2))
    return float(ordered[index][3])


def assess_quality(image: np.ndarray) -> QualityReport:
    gray_full = _to_gray(image)
    height, width = gray_full.shape[:2]
    gray, scale = _resize_to_width(gray_full, ANALYSIS_WIDTH)

    blur = blur_score(gray)
    brightness = float(gray.mean())
    contrast = float(gray.std())
    text_gray, text_scale = _resize_to_width(gray_full, min(width, TEXT_ANALYSIS_MAX_WIDTH))
    boxes = find_text_components(text_gray)
    median_h = _area_weighted_median_height(boxes) / text_scale if boxes else None

    issues: list[QualityIssue] = []

    if brightness < DARK_BLOCKING:
        issues.append(QualityIssue("too_dark", "The photo is too dark to read.",
                                   "Move to a brighter place or turn on the flashlight.", "blocking"))
    elif brightness < DARK_WARNING:
        issues.append(QualityIssue("dim_lighting", "The lighting is quite dim, so some words may be misread.",
                                   "Try better lighting for more accurate results.", "warning"))
    few_text = len(boxes) < MIN_TEXT_COMPONENTS
    # A clean white label is naturally bright; it is only "washed out" when the text has faded too.
    if brightness > BRIGHT_BLOCKING and (contrast < LOW_CONTRAST_WARNING or few_text):
        issues.append(QualityIssue("overexposed", "The photo is too bright or washed out.",
                                   "Avoid direct glare or reflections on the packaging.", "blocking"))

    if contrast < LOW_CONTRAST_BLOCKING and few_text:
        issues.append(QualityIssue("low_contrast", "The text does not stand out from the background.",
                                   "Make sure the ingredient label fills the frame and is well lit.", "blocking"))
    elif contrast < LOW_CONTRAST_WARNING:
        issues.append(QualityIssue("weak_contrast", "The text has weak contrast and may be misread.",
                                   "Avoid shadows and glare on the label.", "warning"))

    if blur < BLUR_BLOCKING:
        issues.append(QualityIssue("too_blurry", "The photo is too blurry to read.",
                                   "Hold the phone steady, tap to focus, and take the photo again.", "blocking"))
    elif blur < BLUR_WARNING:
        issues.append(QualityIssue("slightly_blurry", "The photo is slightly blurry, so some words may be misread.",
                                   "Hold the phone steady and let the camera focus.", "warning"))

    if len(boxes) < MIN_TEXT_BLOCKING and not any(i.severity == "blocking" for i in issues):
        issues.append(QualityIssue("no_text_found", "We couldn't find readable text in this photo.",
                                   "Point the camera at the ingredient list on the package.", "blocking"))
    elif boxes:
        if few_text:
            issues.append(QualityIssue("little_text", "Only a little text was found in this photo.",
                                       "Make sure the whole ingredient list is in the photo.", "warning"))
        if median_h is not None and median_h < SMALL_TEXT_PX:
            issues.append(QualityIssue("text_too_small", "The text in the photo is very small.",
                                       "Move the camera closer so the ingredient text is larger.", "warning"))
        img_h, img_w = text_gray.shape[:2]
        edge = sum(1 for (x, y, w, h) in boxes if x <= 2 or y <= 2 or x + w >= img_w - 2 or y + h >= img_h - 2)
        if edge / len(boxes) > EDGE_TEXT_RATIO:
            issues.append(QualityIssue("label_cut_off", "Part of the label may be cut off at the edge of the photo.",
                                       "Make sure the whole ingredient list is inside the frame.", "warning"))

    return QualityReport(
        width=width,
        height=height,
        blur_score=round(blur, 1),
        brightness=round(brightness, 1),
        contrast=round(contrast, 1),
        text_regions=len(boxes),
        median_text_height_px=round(median_h, 1) if median_h is not None else None,
        issues=issues,
    )
