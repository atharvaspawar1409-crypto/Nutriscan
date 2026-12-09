"""Checks that an uploaded file really is a usable image before any processing.

We look at the file's first bytes ("magic numbers") instead of trusting the file
name or the content type the client sends.
"""

from __future__ import annotations

import cv2
import numpy as np

MIN_SIDE_PX = 200
MAX_PIXELS = 40_000_000  # ~40 megapixels


class ImageValidationError(Exception):
    def __init__(self, code: str, message: str, status_code: int = 400) -> None:
        super().__init__(message)
        self.code = code
        self.message = message
        self.status_code = status_code


def detect_format(data: bytes) -> str | None:
    """Return 'jpeg', 'png' or 'webp' based on the file signature, else None."""
    if data.startswith(b"\xff\xd8\xff"):
        return "jpeg"
    if data.startswith(b"\x89PNG\r\n\x1a\n"):
        return "png"
    if len(data) >= 12 and data[:4] == b"RIFF" and data[8:12] == b"WEBP":
        return "webp"
    return None


def decode_image(data: bytes, max_bytes: int) -> np.ndarray:
    """Validate raw upload bytes and decode them into a BGR image.

    OpenCV applies the photo's EXIF orientation while decoding, so phone photos
    taken sideways come out upright.
    """
    if not data:
        raise ImageValidationError("empty_file", "The uploaded file is empty.")
    if len(data) > max_bytes:
        mb = max_bytes / (1024 * 1024)
        raise ImageValidationError(
            "file_too_large", f"The image is too large. Please use an image under {mb:.0f} MB.", 413
        )
    if detect_format(data) is None:
        raise ImageValidationError(
            "unsupported_file_type", "Please upload a JPEG, PNG or WebP photo of the label.", 415
        )

    image = cv2.imdecode(np.frombuffer(data, dtype=np.uint8), cv2.IMREAD_COLOR)
    if image is None:
        raise ImageValidationError("corrupt_image", "The image could not be opened. It may be damaged.")

    height, width = image.shape[:2]
    if min(height, width) < MIN_SIDE_PX:
        raise ImageValidationError(
            "image_too_small",
            "The image is too small to read. Take a closer, higher-resolution photo of the label.",
            422,
        )
    if height * width > MAX_PIXELS:
        raise ImageValidationError("image_too_large", "The image resolution is too high. Please use a smaller photo.", 413)
    return image
