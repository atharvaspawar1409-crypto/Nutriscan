import json

import pytest

from app.services.allergen_detector import GREEN_DISCLAIMER, analyze_text, check_terms, damerau_distance
from app.services.allergen_dictionary import DICTIONARY_PATH, get_dictionary


def detected(result):
    return {(m.allergen_key, m.matched_ingredient, m.match_type) for m in result.detected}


def uncertain(result):
    return {(m.allergen_key, m.matched_ingredient, m.match_type) for m in result.uncertain}


# ------------------------------------------------------------------ dictionary

def test_dictionary_file_is_valid_and_has_core_allergens():
    raw = json.loads(DICTIONARY_PATH.read_text(encoding="utf-8"))
    keys = [a["key"] for a in raw["allergens"]]
    assert len(keys) == len(set(keys))
    for core in ["peanuts", "milk", "eggs", "soy", "wheat", "tree_nuts", "fish", "shellfish", "sesame"]:
        assert core in keys
    for a in raw["allergens"]:
        assert len(a["terms"]) == len(set(a["terms"])), a["key"]


@pytest.mark.parametrize("typed, key", [
    ("Peanuts", "peanuts"), ("groundnut", "peanuts"), ("Dairy", "milk"), ("Egg", "eggs"), ("Soya", "soy"),
    ("Tree nuts", "tree_nuts"), ("Shellfish", "shellfish"), ("sesame seeds", "sesame"), ("mustard oil", "mustard"),
])
def test_user_input_resolves_to_dictionary(typed, key):
    assert get_dictionary().resolve(typed).key == key


def test_unknown_allergen_becomes_custom_term():
    allergen = get_dictionary().resolve_or_custom("Kiwi")
    assert allergen.custom and allergen.terms == ["kiwi"]


# ------------------------------------------------------------------ matching

def test_exact_match():
    r = analyze_text("Ingredients: sugar, milk, salt", ["milk"])
    assert r.status == "red"
    assert ("milk", "milk", "exact") in detected(r)


def test_synonym_match():
    r = analyze_text("Ingredients: sugar, whey, sodium caseinate", ["milk"])
    assert ("milk", "whey", "exact") in detected(r) or ("milk", "whey", "synonym") in detected(r)
    assert ("milk", "sodium caseinate", "exact") in detected(r)
    r2 = analyze_text("Ingredients: chickpeas, tahini, lemon juice", ["sesame"])
    match = r2.detected[0]
    assert match.matched_term == "tahini" and "sesame" in match.reason.lower()


def test_phrase_match():
    r = analyze_text("Ingredients: skimmed milk powder, sugar", ["milk"])
    assert ("milk", "skimmed milk powder", "phrase") in detected(r)


def test_synonym_inside_longer_ingredient():
    r = analyze_text("Ingredients: whey protein concentrate, cocoa", ["milk"])
    assert ("milk", "whey protein concentrate", "synonym") in detected(r)


def test_context_match_inside_compound_ingredient():
    r = analyze_text("Ingredients: chocolate chips (sugar, cocoa mass, milk fat), oats", ["milk"])
    match = next(m for m in r.detected if m.matched_ingredient == "milk fat")
    assert match.match_type == "context"
    assert match.parent_ingredient == "chocolate chips"
    assert "chocolate chips" in match.reason


def test_declaration_match():
    r = analyze_text("Ingredients: flour, sugar. Contains: Wheat, Soy.", ["soy"])
    assert r.status == "red"
    assert ("soy", "soy", "declaration") in detected(r)


def test_every_match_explains_itself():
    r = analyze_text("Ingredients: wheat flour, egg yolk, peanut oil", ["wheat", "eggs", "peanuts"])
    assert len(r.detected) == 3
    for m in r.detected:
        assert m.reason and m.excerpt and m.certainty == "high" and m.matched_term


def test_ocr_typos_are_fixed_before_matching():
    r = analyze_text("Ingredients: S0Y protein, rice", ["soy"])
    assert r.status == "red"


@pytest.mark.parametrize("text, allergens", [
    ("Ingredients: rice, coconut milk, salt", ["milk"]),
    ("Ingredients: sugar, cocoa butter, vanilla", ["milk"]),
    ("Ingredients: buckwheat, salt", ["wheat"]),
    ("Ingredients: nutmeg, cinnamon, sugar", ["tree nuts"]),
    ("Ingredients: eggplant, tomato, oil", ["eggs"]),
    ("Ingredients: water chestnut, soy-free sauce base, rice", ["tree nuts", "soy"]),
    ("Ingredients: butternut squash, onion", ["tree nuts"]),
    ("Ingredients: shellfish-free fish-free stock, salt", ["fish", "shellfish"]),
    ("Ingredients: buttermilk powder", ["peanuts"]),
    ("Ingredients: cream of tartar, sugar", ["milk"]),
])
def test_unrelated_lookalikes_are_not_flagged(text, allergens):
    r = analyze_text(text, allergens)
    assert r.detected == [], [(m.matched_ingredient, m.matched_term) for m in r.detected]


def test_substrings_inside_other_words_do_not_match():
    r = analyze_text("Ingredients: catfish, peanuts, cashews", ["eggs", "soy"])
    assert r.detected == []
    r2 = analyze_text("Ingredients: shellfish extract", ["fish"])
    assert r2.detected == []


def test_ambiguous_ingredient_needs_manual_check():
    r = analyze_text("Ingredients: potato, lecithin, salt, sugar", ["soy"])
    assert r.status == "yellow"
    assert ("soy", "lecithin", "ambiguous") in uncertain(r)
    assert r.uncertain[0].certainty == "medium"


def test_qualified_ambiguous_term_is_not_flagged():
    r = analyze_text("Ingredients: potato, sunflower lecithin, rice flour, salt", ["soy", "wheat", "eggs"])
    assert r.status == "green", (r.uncertain, r.completeness_issues)


def test_plain_flour_is_ambiguous_for_wheat():
    r = analyze_text("Ingredients: flour, sugar, salt", ["wheat"])
    assert ("wheat", "flour", "ambiguous") in uncertain(r)


def test_fuzzy_match_is_uncertain_not_confirmed():
    r = analyze_text("Ingredients: sugar, casien, cocoa", ["milk"])
    assert r.status == "yellow"
    assert ("milk", "casien", "fuzzy") in uncertain(r)
    assert r.uncertain[0].certainty == "low"


def test_fuzzy_is_conservative_for_common_words():
    r = analyze_text("Ingredients: batter, sugar, water, salt, pepper, onion", ["milk", "eggs", "wheat"])
    assert r.status == "green", r.uncertain


def test_damerau_distance():
    assert damerau_distance("casein", "casien") == 1
    assert damerau_distance("almond", "almond") == 0
    assert damerau_distance("whey", "they") == 1


def test_uncertain_hidden_when_allergen_already_confirmed():
    r = analyze_text("Ingredients: chocolate (sugar, whey powder)", ["milk"])
    assert r.status == "red"
    assert r.uncertain == []


# ------------------------------------------------------------------ precautionary statements

def test_precautionary_statement_is_yellow_not_red():
    r = analyze_text("Ingredients: oats, sugar, salt. May contain peanuts.", ["peanuts"])
    assert r.status == "yellow"
    assert r.detected == []
    assert r.precautionary_statements[0].selected_allergens == ["Peanuts"]


def test_precaution_for_other_allergen_is_listed_but_stays_green():
    r = analyze_text("Ingredients: potato, sunflower oil, salt. Made in a factory that also handles sesame.", ["milk"])
    assert r.status == "green"
    statement = r.precautionary_statements[0]
    assert statement.other_allergens == ["Sesame"] and not statement.unclear


def test_vague_precaution_needs_verification():
    r = analyze_text("Ingredients: potato, oil, salt. May contain traces of other allergens.", ["milk"])
    assert r.status == "yellow"
    assert r.precautionary_statements[0].unclear


def test_generic_nuts_precaution_flags_peanut_profile():
    r = analyze_text("Ingredients: oats, sugar, honey. May contain nuts.", ["peanuts"])
    assert r.status == "yellow"


def test_confirmed_allergen_and_precaution_both_reported():
    r = analyze_text("Ingredients: wheat flour, milk, sugar. May contain traces of peanuts and tree nuts.",
                     ["milk", "peanuts"])
    assert r.status == "red"
    assert r.detected_allergen_names == ["Milk"]
    assert r.precautionary_statements[0].selected_allergens == ["Peanuts"]


# ------------------------------------------------------------------ completeness / status

def test_green_only_with_full_disclaimer_and_no_safe_claim():
    r = analyze_text("Ingredients: rice, sunflower oil, salt, turmeric", ["milk", "peanuts"])
    assert r.status == "green"
    assert r.disclaimer == GREEN_DISCLAIMER
    text = (r.summary + r.disclaimer + r.status_label).lower()
    assert "100%" not in text and "safe" not in text


def test_low_ocr_confidence_prevents_green():
    r = analyze_text("Ingredients: rice, salt, sugar", ["milk"], ocr_confidence=40)
    assert r.status == "yellow"
    assert any("confident" in i for i in r.completeness_issues)


def test_cut_off_text_prevents_green():
    r = analyze_text("Ingredients: rice, salt, sugar, spice blend (", ["milk"])
    assert r.status == "yellow"


def test_no_ingredients_prevents_green():
    r = analyze_text("....", ["milk"])
    assert r.status == "yellow"
    assert r.completeness_issues


def test_single_ingredient_from_ocr_is_suspicious_but_manual_is_fine():
    assert analyze_text("Ingredients: rice", ["milk"], source="ocr").status == "yellow"
    assert analyze_text("Ingredients: rice", ["milk"], source="manual").status == "green"


def test_custom_allergen_matches_literally_and_warns():
    r = analyze_text("Ingredients: kiwi pulp, sugar", ["Kiwi"])
    assert r.status == "red"
    assert any("not in our allergen dictionary" in w for w in r.warnings)


def test_multiple_profile_allergens_deduplicated():
    r = analyze_text("Ingredients: peanuts, salt", ["peanuts", "Groundnut", "PEANUT"])
    assert len(r.checked_allergens) == 1
    assert r.detected_allergen_names == ["Peanuts"]


def test_check_terms():
    results = dict(check_terms(["Whey", "rice", "lecithin"], ["milk", "soy"]))
    assert results["Whey"][0].allergen_key == "milk"
    assert results["rice"] == []
    assert results["lecithin"][0].match_type == "ambiguous"
