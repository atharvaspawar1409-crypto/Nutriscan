import pytest
import pytesseract

from app.services import ocr_service
from app.services.image_preprocessing import preprocess
from app.services.ingredient_parser import parse_label


def fake_data(words, confs):
    n = len(words)
    return {
        "text": words,
        "conf": confs,
        "block_num": [1] * n,
        "par_num": [1] * n,
        "line_num": [1 if i < n // 2 else 2 for i in range(n)],
    }


def test_data_is_rebuilt_into_lines_and_confidence():
    result = ocr_service._data_to_result(
        fake_data(["Ingredients:", "milk,", "", "sugar"], [90, 80, -1, 70]), "t"
    )
    assert result.text == "Ingredients: milk,\nsugar"
    assert result.word_count == 3
    assert result.confidence == 80.0


def test_missing_tesseract_raises_unavailable(monkeypatch, label_image):
    def boom(*a, **k):
        raise pytesseract.TesseractNotFoundError()

    monkeypatch.setattr(pytesseract, "image_to_data", boom)
    with pytest.raises(ocr_service.OcrUnavailableError):
        ocr_service.extract_text(preprocess(label_image))


def test_tesseract_error_raises_failed(monkeypatch, label_image):
    def boom(*a, **k):
        raise pytesseract.TesseractError(1, "bad image")

    monkeypatch.setattr(pytesseract, "image_to_data", boom)
    with pytest.raises(ocr_service.OcrFailedError):
        ocr_service.extract_text(preprocess(label_image))


def test_best_variant_is_chosen(monkeypatch, label_image):
    calls = {"n": 0}

    def fake(image, lang, config, output_type):
        calls["n"] += 1
        if calls["n"] == 1:
            return fake_data(["x", "y"], [95, 95])  # confident but almost empty
        return fake_data(["ingredients:"] + ["milk,"] * 30, [80] * 31)

    monkeypatch.setattr(pytesseract, "image_to_data", fake)
    result = ocr_service.extract_text(preprocess(label_image))
    assert result.word_count == 31


@pytest.mark.tesseract
def test_real_tesseract_reads_clear_label(label_image):
    ocr_service.configure_tesseract()
    if not ocr_service.is_tesseract_available():
        pytest.skip("Tesseract is not installed")
    result = ocr_service.extract_text(preprocess(label_image))
    parsed = parse_label(result.text)
    assert parsed.header_found
    names = " ".join(parsed.ingredient_names)
    assert "wheat flour" in names
    assert "milk solids" in names
    assert any("peanut" in s for s in parsed.precautionary_statements)
