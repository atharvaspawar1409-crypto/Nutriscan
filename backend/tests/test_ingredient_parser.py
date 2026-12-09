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
