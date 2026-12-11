"""OCR spell correction: fixes typical misreads, leaves real words, codes and allergens alone."""

import pytest

from app.services.ocr_correction import best_correction, correct_text, ocr_distance


@pytest.mark.parametrize("misread, expected", [
    ("lodised", "iodised"),
    ("Patm", "palm"),
    ("Sait", "salt"),
    ("vanitta", "vanilla"),
    ("Hazetnuts", "hazelnuts"),
    ("Emutsifier", "emulsifier"),
    ("Conditoner", "conditioner"),
    ("Malda", "maida"),
    ("mik", "milk"),
])
def test_typical_misreads_are_corrected(misread, expected):
    assert best_correction(misread) == expected


@pytest.mark.parametrize("word", [
    "Pearl", "Finger", "Traders", "Flow", "manufacture",  # real English words
    "Haldiram", "Bikanervala",  # unknown names, nothing close
    "milk", "peanuts", "soya",  # vocabulary (incl. allergens) is never changed
    "ou", "oi",  # too short to guess
])
def test_real_or_unknown_words_are_left_alone(word):
    assert best_correction(word) is None


def test_case_and_punctuation_are_kept():
    text, changes = correct_text("INGREDIENTS: Wheat Flour, lodised Sait, (Patm Oil), VANITTA.")
    assert text == "INGREDIENTS: Wheat Flour, iodised Salt, (Palm Oil), VANILLA."
    assert changes == 4


def test_additive_codes_are_not_touched():
    text, _ = correct_text("Colour (INS 150d), Leavening Agents (503ii)")
    assert text == "Colour (INS 150d), Leavening Agents (503ii)"


def test_broken_word_is_rejoined():
    assert correct_text("Rolled Oats, ho ney, Raisins")[0] == "Rolled Oats, honey, Raisins"


def test_ties_are_not_guessed():
    # equally close to several words: leave it for the user to fix
    assert best_correction("bnn") is None


def test_look_alike_letters_cost_less_than_other_changes():
    assert ocr_distance("lodised", "iodised") < ocr_distance("xodised", "iodised")
    assert ocr_distance("rnilk", "milk") < 1.0
