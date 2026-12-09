import numpy as np
import pytest

from app.services.image_validation import ImageValidationError, decode_image, detect_format
from tests.conftest import encode

MAX = 8 * 1024 * 1024


def test_detects_formats_by_signature(label_image):
    assert detect_format(encode(label_image, ".png")) == "png"
    assert detect_format(encode(label_image, ".jpg")) == "jpeg"
    assert detect_format(b"RIFF\x00\x00\x00\x00WEBPVP8 ") == "webp"
    assert detect_format(b"%PDF-1.7 not an image") is None


def test_valid_image_decodes(label_image):
    img = decode_image(encode(label_image), MAX)
    assert img.shape == label_image.shape


@pytest.mark.parametrize(
    "data, code, status",
    [
        (b"", "empty_file", 400),
        (b"GIF89a....", "unsupported_file_type", 415),
        (b"<script>alert(1)</script>", "unsupported_file_type", 415),
        (b"\x89PNG\r\n\x1a\n" + b"broken", "corrupt_image", 400),
    ],
)
def test_invalid_uploads_rejected(data, code, status):
    with pytest.raises(ImageValidationError) as err:
        decode_image(data, MAX)
    assert err.value.code == code
    assert err.value.status_code == status


def test_too_large_file_rejected(label_image):
    data = encode(label_image)
    with pytest.raises(ImageValidationError) as err:
        decode_image(data, max_bytes=len(data) - 1)
    assert err.value.code == "file_too_large"
    assert err.value.status_code == 413


def test_tiny_image_rejected():
    tiny = np.full((100, 150, 3), 255, dtype=np.uint8)
    with pytest.raises(ImageValidationError) as err:
        decode_image(encode(tiny), MAX)
    assert err.value.code == "image_too_small"
