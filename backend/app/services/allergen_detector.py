"""Allergen detection engine.

Compares a parsed ingredient list against the allergens in the user's selected
profile and produces a RED / YELLOW / GREEN result with an explanation for every
finding.

Match types (from most to least certain):
    exact        the ingredient IS the allergen term ("milk")
    declaration  the label's own "Contains: ..." statement names it
    phrase       the allergen name appears inside a longer ingredient ("skimmed milk powder")
    synonym      a known alternative/technical name ("whey", "casein", "tahini")
    context      found inside a compound ingredient ("chocolate (sugar, milk powder)")
    ambiguous    the ingredient MAY contain the allergen ("lecithin", "flour")  -> manual check
    fuzzy        looks like a misspelling of an allergen term ("casien")     -> manual check

Precautionary statements ("may contain peanuts") are reported separately and never
counted as confirmed ingredients.

This engine never declares a product "safe". GREEN only means no selected allergen
was found in the readable text.
"""

from __future__ import annotations

import re
from dataclasses import dataclass, field
from typing import Literal

from app.services.allergen_dictionary import Allergen, AllergenDictionary, get_dictionary
from app.services.ingredient_parser import Ingredient, ParsedLabel, clean_ingredient, normalize_text, parse_label

Status = Literal["red", "yellow", "green"]
MatchType = Literal["exact", "declaration", "phrase", "synonym", "context", "ambiguous", "fuzzy"]
Certainty = Literal["high", "medium", "low"]

LOW_OCR_CONFIDENCE = 60.0
GARBLED_LIMIT = 0.3
FUZZY_MIN_LENGTH = 5

GREEN_DISCLAIMER = (
    "No selected allergen was detected in the readable ingredient list. This does not guarantee "
    "the product is allergen-free. Verify the complete packaging and manufacturer information."
)
GENERAL_DISCLAIMER = (
    "This analysis is based only on the text that could be read and may miss allergens. Always check "
    "the complete packaging and manufacturer information."
)
STATUS_LABELS = {
    "red": "Potential allergen detected",
    "yellow": "Manual verification required",
    "green": "No selected allergen detected",
}

# Everyday ingredient words that must never be "fuzzy matched" to an allergen.
COMMON_WORDS = {
    "sugar", "water", "flour", "starch", "flavour", "flavor", "flavours", "flavors", "colour", "color", "glucose",
    "syrup", "vegetable", "vegetables", "sodium", "citric", "vinegar", "pepper", "spices", "onion", "garlic",
    "tomato", "potato", "potatoes", "cocoa", "vanilla", "vanillin", "sunflower", "rapeseed", "canola", "olive",
    "yeast", "raising", "agents", "agent", "emulsifier", "emulsifiers", "stabiliser", "stabilizer", "thickener",
    "preservative", "antioxidant", "dextrose", "maltodextrin", "fructose", "invert", "batter", "better", "butane",
    "natural", "nature", "identical", "artificial", "added", "extract", "powder", "dried", "refined", "edible",
    "palmolein", "cream", "cheesy", "salted", "roasted", "toasted", "sweet", "sweetener", "sorbitol", "glycerol",
    "glycerine", "pectin", "gelatin", "gelatine", "carrageenan", "xanthan", "acidity", "regulator", "regulators",
    "caramel", "paprika", "turmeric", "chilli", "chili", "cumin", "coriander", "ginger", "cinnamon", "cardamom",
    "cloves", "fennel", "lemon", "orange", "apple", "mango", "banana", "strawberry", "raisins", "dates", "honey",
    "maize", "corn", "cornflour", "rice", "oats", "barley", "millet", "lentil", "lentils", "chickpea", "chickpeas",
    "besan", "pulses", "beans", "carrot", "cabbage", "spinach", "mushroom", "mushrooms", "pasta", "bread",
    "shell", "shells", "almost", "change", "sesame", "wheat", "while", "those", "these", "their", "there",
    "which", "where", "other", "contains", "contain", "traces", "facility", "product", "products", "using",
    "milled", "sliced", "whole", "puree", "pulp", "juice", "concentrate", "solids", "protein", "proteins",
    "fibre", "fiber", "calcium", "iron", "vitamin", "vitamins", "minerals", "niacin", "thiamine", "riboflavin",
    "folic", "phosphate", "carbonate", "bicarbonate", "chloride", "citrate", "lactate", "acetate", "sulphate",
}

_WORD_RE = re.compile(r"[a-z]+")


# --------------------------------------------------------------------------- result types

@dataclass
class AllergenMatch:
    allergen_key: str
    allergen_name: str
    matched_ingredient: str
    matched_term: str
    match_type: MatchType
    certainty: Certainty
    reason: str
    excerpt: str
    parent_ingredient: str | None = None
    position: tuple[int, int] | None = None


@dataclass
class PrecautionaryStatement:
    text: str
    selected_allergens: list[str]  # names of the user's selected allergens it mentions
    other_allergens: list[str]  # other recognised allergens it mentions
    unclear: bool  # mentions no recognisable allergen at all


@dataclass
class CheckedAllergen:
    input: str
    key: str
    name: str
    recognized: bool  # True when found in the dictionary (synonyms used), False = literal custom term
    terms_checked: int


@dataclass
class AnalysisResult:
    status: Status
    status_label: str
    summary: str
    disclaimer: str
    detected: list[AllergenMatch]
    uncertain: list[AllergenMatch]
    precautionary_statements: list[PrecautionaryStatement]
    checked_allergens: list[CheckedAllergen]
    ingredients: list[str]
    analyzed_text: str
    ingredient_text: str
    header_found: bool
    completeness_issues: list[str]
    warnings: list[str] = field(default_factory=list)

    @property
    def detected_allergen_names(self) -> list[str]:
        return sorted({m.allergen_name for m in self.detected})


# --------------------------------------------------------------------------- matching helpers

def _excluded(allergen: Allergen, text: str, span: tuple[int, int]) -> bool:
    # "milk free", "nut-free" style negations right after the term
    if re.match(r"\s*(?:free|-free)\b", text[span[1]:]):
        return True
    for pattern in allergen.exclusions:
        for ex in pattern.finditer(text):
            if ex.start() <= span[0] and span[1] <= ex.end():
                return True
    return False


def find_definite(allergen: Allergen, text: str) -> tuple[str, tuple[int, int]] | None:
    """Longest definite term found in text (terms are sorted longest first)."""
    for term in allergen.terms:
        for m in allergen.patterns[term].finditer(text):
            if not _excluded(allergen, text, m.span()):
                return term, m.span()
    return None


def find_ambiguous(allergen: Allergen, text: str):
    for amb in allergen.ambiguous:
        for m in amb.pattern.finditer(text):
            if re.match(r"\s*(?:free|-free)\b", text[m.end():]):
                continue
            if any(u.search(text) and any(x.start() <= m.start() and m.end() <= x.end() for x in u.finditer(text))
                   for u in amb.unless):
                continue
            return amb, m.span()
    return None


def damerau_distance(a: str, b: str) -> int:
    """Edit distance counting a swap of two neighbouring letters as one edit."""
    rows = len(a) + 1
    cols = len(b) + 1
    d = [[0] * cols for _ in range(rows)]
    for i in range(rows):
        d[i][0] = i
    for j in range(cols):
        d[0][j] = j
    for i in range(1, rows):
        for j in range(1, cols):
            cost = 0 if a[i - 1] == b[j - 1] else 1
            d[i][j] = min(d[i - 1][j] + 1, d[i][j - 1] + 1, d[i - 1][j - 1] + cost)
            if i > 1 and j > 1 and a[i - 1] == b[j - 2] and a[i - 2] == b[j - 1]:
                d[i][j] = min(d[i][j], d[i - 2][j - 2] + 1)
    return d[-1][-1]


def find_fuzzy(allergen: Allergen, text: str, known_words: set[str]) -> tuple[str, str] | None:
    """Conservative: one-letter OCR slips in words of 5+ letters only."""
    single_terms = [t for t in allergen.terms if " " not in t and len(t) >= FUZZY_MIN_LENGTH]
    if not single_terms:
        return None
    for token in _WORD_RE.findall(text):
        if len(token) < FUZZY_MIN_LENGTH or token in COMMON_WORDS or token in known_words:
            continue
        if token.endswith("s") and (token[:-1] in known_words or token[:-1] in COMMON_WORDS):
            continue
        for term in single_terms:
            if abs(len(token) - len(term)) > 1 or token[0] != term[0] and token[-1] != term[-1]:
                continue
            if damerau_distance(token, term) == 1:
                return token, term
    return None


def _definite_reason(allergen: Allergen, term: str, ingredient: str, match_type: MatchType, parent: str | None) -> str:
    note = allergen.notes.get(term)
    if match_type == "exact":
        base = f"'{ingredient}' is listed as an ingredient."
    elif match_type == "phrase":
        base = f"'{ingredient}' contains '{term}'."
    elif match_type == "declaration":
        base = f"The label's allergen statement lists '{ingredient}'."
    else:
        base = f"'{term}' is a known {allergen.name.lower()} ingredient."
    if match_type == "context" and parent:
        base = f"'{ingredient}' is part of '{parent}'. " + (note or f"'{term}' indicates {allergen.name.lower()}.")
        return base
    return f"{base} {note}" if note else base


def _classify(allergen: Allergen, term: str, ingredient: Ingredient) -> MatchType:
    if ingredient.parent:
        return "context"
    stripped = re.sub(r"(?:e?s)$", "", ingredient.text)
    if ingredient.text == term or stripped == term or ingredient.text == term + "s":
        return "exact"
    if term in allergen.primary_terms or any(p in term.split() for p in allergen.primary_terms):
        return "phrase"
    return "synonym"


# --------------------------------------------------------------------------- analysis

def _match_ingredient(
    allergen: Allergen,
    ingredient: Ingredient,
    parsed: ParsedLabel,
    dictionary: AllergenDictionary,
    is_declaration: bool,
) -> tuple[AllergenMatch | None, AllergenMatch | None]:
    """Returns (definite match, uncertain match) for one allergen and one ingredient."""
    excerpt = ("Contains: " + ", ".join(parsed.declarations)) if is_declaration else parsed.excerpt(ingredient)
    position = None if is_declaration else (ingredient.start, ingredient.end)

    definite = find_definite(allergen, ingredient.text)
    if definite:
        term, _ = definite
        match_type: MatchType = "declaration" if is_declaration else _classify(allergen, term, ingredient)
        return AllergenMatch(
            allergen_key=allergen.key,
            allergen_name=allergen.name,
            matched_ingredient=ingredient.text,
            matched_term=term,
            match_type=match_type,
            certainty="high",
            reason=_definite_reason(allergen, term, ingredient.text, match_type, ingredient.parent),
            excerpt=excerpt,
            parent_ingredient=ingredient.parent,
            position=position,
        ), None

    ambiguous = find_ambiguous(allergen, ingredient.text)
    if ambiguous:
        amb, _ = ambiguous
        return None, AllergenMatch(
            allergen_key=allergen.key,
            allergen_name=allergen.name,
            matched_ingredient=ingredient.text,
            matched_term=amb.term,
            match_type="ambiguous",
            certainty="medium",
            reason=amb.reason,
            excerpt=excerpt,
            parent_ingredient=ingredient.parent,
            position=position,
        )

    fuzzy = find_fuzzy(allergen, ingredient.text, dictionary.known_words)
    if fuzzy:
        token, term = fuzzy
        return None, AllergenMatch(
            allergen_key=allergen.key,
            allergen_name=allergen.name,
            matched_ingredient=ingredient.text,
            matched_term=term,
            match_type="fuzzy",
            certainty="low",
            reason=(
                f"'{token}' looks very similar to '{term}' ({allergen.name.lower()}). This may be a text-reading "
                "error. Check the word on the original label and correct the text if needed."
            ),
            excerpt=excerpt,
            parent_ingredient=ingredient.parent,
            position=position,
        )
    return None, None


def _mentions(allergen: Allergen, text: str) -> bool:
    return find_definite(allergen, text) is not None or find_ambiguous(allergen, text) is not None


def _analyze_precautions(
    statements: list[str], targets: list[Allergen], dictionary: AllergenDictionary
) -> list[PrecautionaryStatement]:
    results = []
    target_keys = {t.key for t in targets}
    for statement in statements:
        selected = [t.name for t in targets if _mentions(t, statement)]
        others = [
            a.name for a in dictionary.allergens.values()
            if a.key not in target_keys and find_definite(a, statement) is not None
        ]
        results.append(PrecautionaryStatement(
            text=statement,
            selected_allergens=selected,
            other_allergens=others,
            unclear=not selected and not others,
        ))
    return results


def _completeness_issues(parsed: ParsedLabel, ocr_confidence: float | None, source: str) -> list[str]:
    issues: list[str] = []
    if not parsed.ingredients and not parsed.declared_items:
        issues.append("We couldn't identify any ingredients in the text.")
        return issues
    if source == "ocr" and len(parsed.ingredients) < 2 and not parsed.declared_items:
        issues.append("Only a very short ingredient list was read. Part of the label may be missing.")
    if ocr_confidence is not None and ocr_confidence < LOW_OCR_CONFIDENCE:
        issues.append(
            f"The text reader was not confident ({ocr_confidence:.0f}%). Some words may have been misread."
        )
    if parsed.unbalanced_brackets:
        issues.append("The ingredient list has unclosed brackets, so part of it may be missing.")
    if parsed.ends_abruptly:
        issues.append("The ingredient list seems to end mid-way. Make sure the whole list was captured.")
    if parsed.garbled_ratio > GARBLED_LIMIT:
        issues.append("Many words could not be read clearly. Please check and correct the text.")
    return issues


def _dedupe(matches: list[AllergenMatch]) -> list[AllergenMatch]:
    seen: set[tuple[str, str, str]] = set()
    unique = []
    for m in matches:
        key = (m.allergen_key, m.matched_ingredient, m.match_type)
        if key not in seen:
            seen.add(key)
            unique.append(m)
    return unique


def analyze_text(
    text: str,
    selected_allergens: list[str],
    ocr_confidence: float | None = None,
    source: Literal["ocr", "manual"] = "ocr",
    dictionary: AllergenDictionary | None = None,
) -> AnalysisResult:
    dictionary = dictionary or get_dictionary()
    parsed = parse_label(text)

    targets: list[Allergen] = []
    checked: list[CheckedAllergen] = []
    seen_keys: set[str] = set()
    for raw in selected_allergens:
        allergen = dictionary.resolve_or_custom(raw)
        if not allergen.terms or not allergen.terms[0] or allergen.key in seen_keys:
            continue
        seen_keys.add(allergen.key)
        targets.append(allergen)
        checked.append(CheckedAllergen(
            input=raw,
            key=allergen.key,
            name=allergen.name,
            recognized=not allergen.custom,
            terms_checked=len(allergen.terms) + len(allergen.ambiguous),
        ))

    detected: list[AllergenMatch] = []
    uncertain: list[AllergenMatch] = []
    for allergen in targets:
        for ingredient in parsed.ingredients:
            hit, maybe = _match_ingredient(allergen, ingredient, parsed, dictionary, is_declaration=False)
            if hit:
                detected.append(hit)
            elif maybe:
                uncertain.append(maybe)
        for item in parsed.declared_items:
            hit, maybe = _match_ingredient(allergen, item, parsed, dictionary, is_declaration=True)
            if hit:
                detected.append(hit)
            elif maybe and maybe.match_type == "ambiguous":
                uncertain.append(maybe)

    detected = _dedupe(detected)
    # An allergen that is already confirmed does not also need an "uncertain" entry for the same ingredient.
    # (Already shown in red, so a "maybe" for the same allergen would only add noise.)
    confirmed = {m.allergen_key for m in detected}
    uncertain = [m for m in _dedupe(uncertain) if m.allergen_key not in confirmed]

    precautions = _analyze_precautions(parsed.precautionary_statements, targets, dictionary)
    completeness = _completeness_issues(parsed, ocr_confidence, source)

    warnings: list[str] = []
    if not parsed.header_found and parsed.ingredients:
        warnings.append(
            "No 'Ingredients' heading was found, so all of the text was analysed. Make sure the text is the "
            "ingredient list."
        )
    for c in checked:
        if not c.recognized:
            warnings.append(
                f"'{c.input}' is not in our allergen dictionary, so only that exact word was searched. "
                "Other names for it would not be detected."
            )

    relevant_precautions = [p for p in precautions if p.selected_allergens or p.unclear]

    if detected:
        status: Status = "red"
        names = sorted({m.allergen_name for m in detected})
        summary = f"Potential allergen{'s' if len(names) > 1 else ''} found: {', '.join(names)}."
        disclaimer = GENERAL_DISCLAIMER
    elif uncertain or relevant_precautions or completeness:
        status = "yellow"
        reasons = []
        if uncertain:
            reasons.append(f"{len(uncertain)} ingredient{'s' if len(uncertain) > 1 else ''} need{'s' if len(uncertain) == 1 else ''} checking")
        if relevant_precautions:
            reasons.append("the label has a precautionary allergen statement")
        if completeness:
            reasons.append("the ingredient text may be incomplete")
        summary = "We couldn't confirm the result: " + "; ".join(reasons) + "."
        disclaimer = GENERAL_DISCLAIMER
    else:
        status = "green"
        summary = "No selected allergen was detected in the readable ingredient list."
        disclaimer = GREEN_DISCLAIMER

    return AnalysisResult(
        status=status,
        status_label=STATUS_LABELS[status],
        summary=summary,
        disclaimer=disclaimer,
        detected=detected,
        uncertain=uncertain,
        precautionary_statements=precautions,
        checked_allergens=checked,
        ingredients=parsed.ingredient_names,
        analyzed_text=parsed.normalized_text,
        ingredient_text=parsed.ingredient_text,
        header_found=parsed.header_found,
        completeness_issues=completeness,
        warnings=warnings,
    )


def check_terms(terms: list[str], allergens: list[str] | None = None,
                dictionary: AllergenDictionary | None = None) -> list[tuple[str, list[AllergenMatch]]]:
    """Check single ingredient terms against selected allergens (or every dictionary allergen)."""
    dictionary = dictionary or get_dictionary()
    targets = [dictionary.resolve_or_custom(a) for a in allergens] if allergens else list(dictionary.allergens.values())
    results = []
    for raw in terms:
        cleaned = clean_ingredient(normalize_text(raw))
        ingredient = Ingredient(cleaned, raw, 0, len(cleaned))
        fake = ParsedLabel(cleaned, cleaned, [ingredient], [], [], [], True)
        matches = []
        for allergen in targets:
            hit, maybe = _match_ingredient(allergen, ingredient, fake, dictionary, is_declaration=False)
            if hit or maybe:
                matches.append(hit or maybe)
        results.append((raw, matches))
    return results
