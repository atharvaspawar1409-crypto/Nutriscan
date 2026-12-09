"""Turns raw label text (from OCR or typed by the user) into a structured ingredient list.

Steps:
    1. normalise text (lowercase, join broken lines, fix safe OCR digit/letter swaps)
    2. split into sentences
    3. pull out precautionary statements ("may contain ...") - kept SEPARATE from ingredients
    4. pull out allergen declarations ("Contains: milk, soy")
    5. locate the ingredient section ("Ingredients: ...") and cut off nutrition tables etc.
    6. split the ingredient section into individual ingredients, keeping sub-ingredients
       in brackets linked to their parent ("chocolate (sugar, milk powder)")
    7. clean and de-duplicate
"""

from __future__ import annotations

import itertools
import json
import re
import unicodedata
from dataclasses import dataclass, field
from functools import lru_cache
from pathlib import Path

# --------------------------------------------------------------------------- normalisation

_QUOTES = {"‘": "'", "’": "'", "“": '"', "”": '"', "–": "-", "—": "-", " ": " "}
# Tokens like e322, ins 471, b12, d3, omega3 are legitimate mixes of letters and digits.
_LEGIT_ALNUM = re.compile(r"^(?:e|ins|b|d|k|vitamin|omega|c|e\d)?\d+[a-z]?$|^\d+(?:st|nd|rd|th|g|mg|kg|ml|l|kcal|kj)$")
_OCR_DIGIT_MAP = str.maketrans({"0": "o", "1": "l", "5": "s"})


def _fix_ocr_token(match: re.Match) -> str:
    token = match.group(0)
    letters = sum(c.isalpha() for c in token)
    digits = [c for c in token if c.isdigit()]
    if letters < 2 or not digits or _LEGIT_ALNUM.match(token):
        return token
    # Only fix the digits OCR most often confuses with letters, and only inside words.
    if all(d in "015" for d in digits) and token[0].isalpha():
        return token.translate(_OCR_DIGIT_MAP)
    return token


# OCR look-alikes: characters Tesseract returns in place of letters on curved or glossy packs.
_LOOKALIKES = {
    "0": "o", "1": "il", "2": "z", "3": "e", "4": "a", "5": "s", "6": "b", "7": "t", "8": "b", "9": "og",
    ":": "i", "|": "il", "!": "il",
}
_LOOKALIKE_TOKEN = re.compile(r"[a-z0-9:|!]+")
_DATA_DIR = Path(__file__).resolve().parent.parent / "data"


@lru_cache(maxsize=1)
def _known_words() -> frozenset[str]:
    """Words a garbled token may be repaired into: common label words plus allergen terms."""
    words: set[str] = set()
    for line in (_DATA_DIR / "ingredient_words.txt").read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if line and not line.startswith("#"):
            words.add(line.lower())
    data = json.loads((_DATA_DIR / "allergen_dictionary.json").read_text(encoding="utf-8"))
    for allergen in data.get("allergens", []):
        for term in [*allergen.get("terms", []), *allergen.get("primary_terms", [])]:
            words.update(w for w in re.findall(r"[a-z]+", term.lower()) if len(w) >= 4)
    return frozenset(words)


def _repair_lookalikes(match: re.Match) -> str:
    """'19d:zed' -> 'iodized'. Conservative: the token must be mostly letters, and a look-alike
    substitution must produce an exact known word; otherwise the token is left unchanged."""
    token = match.group(0)
    odd = [i for i, ch in enumerate(token) if not ch.isalpha()]
    letters = len(token) - len(odd)
    if not odd or len(token) < 4 or letters < 2 or letters * 2 < len(token) or len(odd) > 4:
        return token
    if _LEGIT_ALNUM.match(token) or token.isdigit():
        return token
    options = [_LOOKALIKES.get(token[i], "") for i in odd]
    if not all(options):
        return token
    known = _known_words()
    chars = list(token)
    for combo in itertools.product(*options):
        for i, ch in zip(odd, combo):
            chars[i] = ch
        candidate = "".join(chars)
        if candidate in known:
            return candidate
    return token


_SPLIT_WORD_RE = re.compile(r"\b([a-z]{1,12}) ([a-z]{1,12})\b")


def _join_split_word(match: re.Match) -> str:
    """'sug r' -> 'sugar', 'whe at' -> 'wheat'. OCR sometimes drops a faint letter and leaves
    a gap. Two fragments are joined only when neither is a known word on its own, one of
    them is very short, and joining them (directly or with ONE missing letter) gives an
    exact known word of 5+ letters. Real word pairs such as 'corn grits' are never touched."""
    a, b = match.group(1), match.group(2)
    known = _known_words()
    if a in known or b in known or min(len(a), len(b)) > 2:
        return match.group(0)
    if a + b in known and len(a + b) >= 5:
        return a + b
    hits = {a + ch + b for ch in "abcdefghijklmnopqrstuvwxyz" if a + ch + b in known}
    if len(hits) == 1 and len(next(iter(hits))) >= 5:
        return hits.pop()
    return match.group(0)


_PERCENT_CLOSE_RE = re.compile(r"(\(\s*\d+(?:\.\d+)?\s*%)\s*[|l1i\]}]?(?=\s*[,;.]|\s|$)")


def _repair_brackets(text: str) -> str:
    """Fix brackets OCR commonly breaks: "(90%|" or "(90%" -> "(90%)", and a stray "|" that
    stands for a closing bracket. Without this, one broken bracket would make every later
    ingredient look like part of the first one."""
    text = _PERCENT_CLOSE_RE.sub(r"\1)", text)
    out: list[str] = []
    depth = 0
    for ch in text:
        if ch in "([{":
            depth += 1
        elif ch in ")]}":
            depth = max(0, depth - 1)
        elif ch == "|":
            if depth:
                depth -= 1
                out.append(")")
            else:
                out.append(" ")
            continue
        out.append(ch)
    return "".join(out)


def normalize_text(text: str) -> str:
    """Lowercase and clean text while keeping its meaning. Used for labels AND dictionary terms."""
    text = unicodedata.normalize("NFKC", text or "")
    for bad, good in _QUOTES.items():
        text = text.replace(bad, good)
    # Re-join words split across lines with a hyphen: "whe-\nat" -> "wheat".
    text = re.sub(r"(\w)-\s*\n\s*(\w)", r"\1\2", text)
    text = text.replace("\r", "\n").replace("\n", " ").replace("\t", " ")
    text = text.lower()
    text = re.sub(r"(?<=[a-z])\|(?=[a-z])", "l", text)  # "mi|k" -> "milk"
    text = _LOOKALIKE_TOKEN.sub(_repair_lookalikes, text)  # "19d:zed" -> "iodized"
    text = _SPLIT_WORD_RE.sub(_join_split_word, text)  # "sug r" -> "sugar"
    text = re.sub(r"[a-z0-9]+", _fix_ocr_token, text)
    text = _repair_brackets(text)
    text = text.replace("'", "")  # "brewer's" -> "brewers", "za'atar" -> "zaatar"
    text = re.sub(r"(?<=[a-z0-9])-(?=[a-z0-9])", " ", text)  # "gluten-free" -> "gluten free"
    text = re.sub(r"\s+([,.;:)\]])", r"\1", text)
    text = re.sub(r"([(\[])\s+", r"\1", text)
    text = re.sub(r"\s+", " ", text)
    return text.strip()


# --------------------------------------------------------------------------- statement patterns

PRECAUTION_RE = re.compile(
    r"\bmay\s+(?:also\s+)?contain\b"
    r"|\bmay\s+(?:also\s+)?be\s+present\b"
    r"|\b(?:contains?\s+|with\s+)?(?:possible\s+)?traces?\s+of\b"
    r"|\b(?:produced|processed|manufactured|made|packed|prepared|packaged|handled)\b[^.]{0,80}?"
    r"\b(?:facility|facilities|factory|plant|premises|site|kitchen|equipment|line|lines|environment)\b"
    r"|\bnot\s+suitable\s+for\b"
    r"|\bcannot\s+guarantee\b|\bcan\s*not\s+be\s+guaranteed\b|\bnot\s+guaranteed\b"
    r"|\bcross\s+contamination\b|\bcross\s+contact\b"
)

_DECL_HEADER = r"(?:allergy\s+advice|allergen\s+information|allergen\s+declaration|allergen\s+info|allergens)"
CONTAINS_RE = re.compile(
    rf"(?:\b{_DECL_HEADER}\s*[:\-]\s*)?\bcontains?\s*:\s*"
    rf"|^\s*(?:{_DECL_HEADER}\s*[:\-]?\s*)?contains\s+(?!traces?\b|\d|less\b|one\s+or\s+more\b|no\b|added\b|naturally\b)"
    rf"|\b{_DECL_HEADER}\s*[:\-]\s*"
)

INGREDIENT_HEADER_RE = re.compile(r"\b[il1]ngr[e3]?d[il1]ents?\b(?:\s+list)?\s*[:\-.]?\s*")

SECTION_END_RE = re.compile(
    r"\b(?:nutrition(?:al)?\s+(?:information|facts|value|values|info)|nutrition|typical\s+values"
    r"|energy\s*\(?kcal|storage|store\s+in|keep\s+refrigerated|best\s+before|use\s+by|expiry|mfg\.?\s+date"
    r"|manufactured\s+by|marketed\s+by|packed\s+by|distributed\s+by|imported\s+by|net\s+(?:wt|weight|quantity|qty)"
    r"|directions|serving\s+suggestion|preparation|mrp|batch\s+no|lot\s+no|fssai|lic\.?\s+no|customer\s+care"
    r"|for\s+allergens|allergy\s+advice|allergen\s+information)\b"
)

_SENTENCE_SPLIT_RE = re.compile(r"(?<=[.!?])\s+")


# --------------------------------------------------------------------------- data classes

@dataclass
class Ingredient:
    text: str  # cleaned, normalised ingredient name
    raw: str  # text as it appeared in the section
    start: int  # span in ParsedLabel.ingredient_text
    end: int
    parent: str | None = None


@dataclass
class ParsedLabel:
    normalized_text: str
    ingredient_text: str
    ingredients: list[Ingredient]
    precautionary_statements: list[str]
    declarations: list[str]
    declared_items: list[Ingredient]
    header_found: bool
    unbalanced_brackets: bool = False
    ends_abruptly: bool = False
    garbled_ratio: float = 0.0
    notes: list[str] = field(default_factory=list)

    @property
    def ingredient_names(self) -> list[str]:
        return [i.text for i in self.ingredients]

    def excerpt(self, ingredient: Ingredient, width: int = 40) -> str:
        source = self.ingredient_text
        start = max(0, ingredient.start - width)
        end = min(len(source), ingredient.end + width)
        prefix = "..." if start > 0 else ""
        suffix = "..." if end < len(source) else ""
        return f"{prefix}{source[start:end].strip()}{suffix}"


# --------------------------------------------------------------------------- helpers

def clean_ingredient(raw: str) -> str:
    s = raw.lower()
    s = re.sub(r"\d+(?:[.,]\d+)?\s*%", " ", s)  # percentages
    s = re.sub(r"[^a-z0-9\s&/:]", " ", s)
    s = re.sub(r"\s+", " ", s).strip(" &/:")
    s = re.sub(r"^(?:and|&|with|contains?|including|incl|of)\s+", "", s)
    s = re.sub(r"\s+(?:and|&|or)$", "", s).strip()
    if re.fullmatch(r"\d{3,4}[a-z]?(?:\s+[ivx]+)?", s):
        s = "ins " + s  # "emulsifier (322)" -> child "ins 322"
    if len(s) < 2 or not re.search(r"[a-z]", s):
        return ""
    return s


def split_ingredients(section: str) -> list[Ingredient]:
    """Split on , ; and brackets. Items inside brackets get the preceding item as parent."""
    items: list[Ingredient] = []
    parents: list[str | None] = []
    seen: set[tuple[str, str | None]] = set()
    last_item: str | None = None
    start = 0

    def flush(end: int) -> str | None:
        nonlocal last_item
        raw = section[start:end]
        cleaned = clean_ingredient(raw)
        if not cleaned:
            return None
        lead = len(raw) - len(raw.lstrip())
        parent = parents[-1] if parents else None
        key = (cleaned, parent)
        if key not in seen:
            seen.add(key)
            items.append(Ingredient(cleaned, raw.strip(), start + lead, start + len(raw.rstrip()), parent))
        last_item = cleaned
        return cleaned

    for i, ch in enumerate(section):
        if ch in ",;":
            flush(i)
            start = i + 1
        elif ch in "([{":
            name = flush(i)
            parents.append(name or last_item or (parents[-1] if parents else None))
            start = i + 1
        elif ch in ")]}":
            flush(i)
            if parents:
                parents.pop()
            start = i + 1
    flush(len(section))

    # Drop exact duplicates across different parents only when the parent adds nothing.
    unique: list[Ingredient] = []
    names: set[str] = set()
    for item in items:
        if item.parent is None and item.text in names:
            continue
        names.add(item.text)
        unique.append(item)
    return unique


def _garbled_ratio(text: str) -> float:
    tokens = re.findall(r"[a-z0-9]+", text)
    if not tokens:
        return 0.0
    garbled = 0
    for tok in tokens:
        if tok.isdigit() or _LEGIT_ALNUM.match(tok):
            continue
        has_digit = any(c.isdigit() for c in tok)
        no_vowel = len(tok) >= 4 and not re.search(r"[aeiouy]", tok)
        if has_digit or no_vowel:
            garbled += 1
    return garbled / len(tokens)


def _find_section(text: str) -> tuple[str, bool]:
    header = INGREDIENT_HEADER_RE.search(text)
    if header:
        body = text[header.end():]
        end = SECTION_END_RE.search(body)
        return (body[: end.start()] if end else body).strip(" .;:"), True
    return text.strip(" .;:"), False


# --------------------------------------------------------------------------- main entry

def parse_label(text: str) -> ParsedLabel:
    normalized = normalize_text(text)
    sentences = [s for s in _SENTENCE_SPLIT_RE.split(normalized) if s.strip()]

    precautions: list[str] = []
    declarations: list[str] = []
    declared_items: list[Ingredient] = []
    remaining: list[str] = []

    for sentence in sentences:
        precaution = PRECAUTION_RE.search(sentence)
        if precaution:
            statement = sentence[precaution.start():].strip(" .;,")
            if statement:
                precautions.append(statement)
            sentence = sentence[: precaution.start()]
        declaration = CONTAINS_RE.search(sentence)
        if declaration:
            listed = sentence[declaration.end():].strip(" .;,")
            if listed:
                declarations.append(sentence[declaration.start():].strip(" .;,"))
                declared_items.extend(split_ingredients(listed))
            sentence = sentence[: declaration.start()]
        if sentence.strip(" .;,"):
            remaining.append(sentence.strip())

    rest = " ".join(remaining)
    section, header_found = _find_section(rest)
    ingredients = split_ingredients(section)

    notes: list[str] = []
    if not header_found:
        notes.append("no_ingredient_header")

    return ParsedLabel(
        normalized_text=normalized,
        ingredient_text=section,
        ingredients=ingredients,
        precautionary_statements=precautions,
        declarations=declarations,
        declared_items=declared_items,
        header_found=header_found,
        unbalanced_brackets=section.count("(") + section.count("[") != section.count(")") + section.count("]"),
        ends_abruptly=bool(re.search(r"(?:[,(&:]|\band|\bor|\bof)\s*$", section)),
        garbled_ratio=round(_garbled_ratio(section), 3),
        notes=notes,
    )
