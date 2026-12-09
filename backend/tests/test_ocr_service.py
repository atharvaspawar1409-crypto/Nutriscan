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


# --- Noise lines from packaging graphics next to a tightly cropped ingredient list (2026-12-09) ---


def lines_data(lines):
    """lines: list of (words, confidences) -> Tesseract-style dict, one line each."""
    data = {"text": [], "conf": [], "block_num": [], "par_num": [], "line_num": []}
    for n, (words, confs) in enumerate(lines, start=1):
        for w, c in zip(words, confs):
            data["text"].append(w)
            data["conf"].append(c)
            data["block_num"].append(1)
            data["par_num"].append(1)
            data["line_num"].append(n)
    return data


def test_low_confidence_gibberish_lines_are_dropped_and_do_not_lower_confidence():
    result = ocr_service._data_to_result(lines_data([
        (["~=#", "\\|", "Vw", "jjk"], [12, 20, 15, 18]),
        (["Ingredients:", "Wheat", "flour,", "sugar,", "salt."], [91, 88, 90, 86, 89]),
        (["r%", "{|", "xq"], [25, 10, 30]),
    ]), "t")
    assert result.text == "Ingredients: Wheat flour, sugar, salt."
    assert result.confidence > 85


def test_badly_read_real_ingredient_lines_are_kept_for_the_user_to_fix():
    result = ocr_service._data_to_result(lines_data([
        (["Ingredients:", "corn", "grits"], [90, 85, 80]),
        (["Sug", "r,", "cereal", "extract,", "INS", "322"], [35, 30, 40, 38, 33, 36]),
    ]), "t")
    assert "cereal extract" in result.text
    assert "INS 322" in result.text


def test_a_single_line_is_never_dropped():
    result = ocr_service._data_to_result(lines_data([(["~=#", "Vw"], [10, 12])]), "t")
    assert result.text == "~=# Vw"
