import pytest
from app.services.ingredient_parser import clean_ingredient, normalize_text, parse_label


def test_normalization_fixes_safe_ocr_mistakes():
    assert normalize_text("S0Y Lecithin") == "soy lecithin"
    assert normalize_text("Mi|k powder") == "milk powder"
    assert normalize_text("mi1k") == "milk"
    assert normalize_text("whe-\nat flour") == "wheat flour"
    assert normalize_text("Gluten-Free  \n oats") == "gluten free oats"


def test_normalization_keeps_real_codes():
    assert normalize_text("E322, INS 471, vitamin B12, 2.5%") == "e322, ins 471, vitamin b12, 2.5%"


def test_clean_ingredient():
    assert clean_ingredient(" Wheat Flour (62%)") == "wheat flour"
    assert clean_ingredient("and salt.") == "salt"
    assert clean_ingredient("322") == "ins 322"
    assert clean_ingredient("62%") == ""


def test_finds_ingredient_section_and_stops_at_nutrition():
    parsed = parse_label("Choco Biscuits\nIngredients: wheat flour, sugar, cocoa\nNutrition information per 100g energy 450kcal")
    assert parsed.header_found
    assert parsed.ingredient_names == ["wheat flour", "sugar", "cocoa"]


def test_missing_header_uses_all_text():
    parsed = parse_label("sugar, salt, rice")
    assert not parsed.header_found
    assert parsed.ingredient_names == ["sugar", "salt", "rice"]


def test_sub_ingredients_keep_their_parent():
    parsed = parse_label("Ingredients: milk chocolate (sugar, cocoa butter, whole milk powder), hazelnuts (13%)")
    by_name = {i.text: i.parent for i in parsed.ingredients}
    assert by_name["milk chocolate"] is None
    assert by_name["whole milk powder"] == "milk chocolate"
    assert by_name["hazelnuts"] is None
    assert "13" not in " ".join(parsed.ingredient_names)


def test_duplicates_removed():
    parsed = parse_label("Ingredients: salt, sugar, Salt, SUGAR")
    assert parsed.ingredient_names == ["salt", "sugar"]


def test_precautionary_statements_are_separated():
    parsed = parse_label(
        "Ingredients: oats, sugar. May contain traces of peanuts. "
        "Produced in a facility that also handles milk."
    )
    assert parsed.ingredient_names == ["oats", "sugar"]
    assert parsed.precautionary_statements == [
        "may contain traces of peanuts",
        "produced in a facility that also handles milk",
    ]


def test_precaution_without_full_stop():
    parsed = parse_label("Ingredients: rice, salt, may contain nuts")
    assert parsed.ingredient_names == ["rice", "salt"]
    assert parsed.precautionary_statements == ["may contain nuts"]


def test_contains_declaration_is_extracted():
    parsed = parse_label("Ingredients: flour, sugar. Allergy advice: Contains: wheat, milk.")
    assert parsed.ingredient_names == ["flour", "sugar"]
    assert [i.text for i in parsed.declared_items] == ["wheat", "milk"]


def test_us_style_contains_less_than_is_not_a_declaration():
    parsed = parse_label("Ingredients: corn, oil. Contains 2% or less of salt, paprika.")
    assert parsed.declared_items == []


def test_incomplete_signals():
    parsed = parse_label("Ingredients: sugar, cocoa (cocoa mass, ")
    assert parsed.unbalanced_brackets
    assert parsed.ends_abruptly


def test_excerpt_points_at_ingredient():
    parsed = parse_label("Ingredients: sugar, whey powder, salt")
    whey = next(i for i in parsed.ingredients if i.text == "whey powder")
    assert "whey powder" in parsed.excerpt(whey)


# --- Regression: cornflakes label scanned on a phone (2026-12-09) ---

CORNFLAKES_OCR = (
    "INGREDIENTS: Corn grits (90%|, Sugar, Cereal extract 19d:zed salt, Vitamins, "
    "Antioxidant {INS 3076}, Minerals."
)


def test_ocr_broken_percentage_bracket_does_not_swallow_later_ingredients():
    parsed = parse_label(CORNFLAKES_OCR)
    by_name = {i.text: i.parent for i in parsed.ingredients}
    assert by_name["sugar"] is None
    assert by_name["cereal extract iodized salt"] is None
    assert by_name["ins 3076"] == "antioxidant"
    assert not parsed.unbalanced_brackets


@pytest.mark.parametrize("raw", ["corn grits (90%, sugar", "corn grits (90%l, sugar", "corn grits (90% ] sugar"])
def test_unclosed_percentage_brackets_are_closed(raw):
    assert normalize_text(raw).startswith("corn grits (90%)")


def test_stray_pipe_closes_open_bracket_or_becomes_space():
    assert normalize_text("chocolate (cocoa, sugar| milk") == "chocolate (cocoa, sugar) milk"
    assert normalize_text("salt | sugar") == "salt sugar"


@pytest.mark.parametrize(
    ("garbled", "fixed"),
    [("19d:zed salt", "iodized salt"), ("wh3at flour", "wheat flour"), ("5ugar", "sugar"), ("c0rn", "corn")],
)
def test_lookalike_misreads_are_repaired_to_known_words(garbled, fixed):
    assert normalize_text(garbled) == fixed


@pytest.mark.parametrize("token", ["ins 322", "e471", "vitamin b12", "omega3", "100g", "x9z:q", "salt:"])
def test_lookalike_repair_leaves_codes_and_unknown_tokens_alone(token):
    assert normalize_text(token) == token

# --- Regression: second cornflakes scan read "Sugar" as "Sug r" (2026-12-09) ---


@pytest.mark.parametrize(
    ("garbled", "fixed"),
    [("Sug r, salt", "sugar, salt"), ("s ugar", "sugar"), ("whe at flour", "wheat flour"), ("or ange", "orange")],
)
def test_word_split_by_a_dropped_letter_is_rejoined(garbled, fixed):
    assert normalize_text(garbled) == fixed


@pytest.mark.parametrize("pair", ["corn grits", "vitamin e", "milk solids", "gum arabic", "soy a", "salt e", "a b c"])
def test_real_word_pairs_are_not_joined(pair):
    assert normalize_text(pair) == pair


def test_rejoined_sugar_is_listed_as_its_own_ingredient():
    parsed = parse_label("INGREDIENTS: Corn grits (90%), Sug r, Iodised salt.")
    assert "sugar" in [i.text for i in parsed.ingredients]
