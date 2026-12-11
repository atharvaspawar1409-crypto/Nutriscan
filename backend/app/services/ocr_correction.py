"""Correct common OCR misreads in label text using a food-label vocabulary.

Tesseract often gets one or two letters of a word wrong ("lodised" for "iodised", "Patm" for
"Palm", "vanitta" for "vanilla"). A word that is not in the vocabulary is replaced by the
closest vocabulary word, but only when:

* the match is close enough for the word's length (short words need a nearly exact match),
* exactly one vocabulary word is closest (ties are left alone), and
* the word has no digits (additive codes such as "INS 322" are handled elsewhere), and
* the word is not a real English word (Tesseract's own English dictionary), so unusual but
  correct words such as "Pearl millet" or brand names that are words stay as they are.

Letter swaps that OCR typically makes (l/i/t, c/e, rn/m, ...) count as smaller edits than
other changes. Words in the vocabulary, including every allergen term, are never changed,
so a correction can't hide an allergen. The user still reviews the text before analysis.
"""

from __future__ import annotations

import json
import re
from functools import lru_cache
from pathlib import Path

DATA_DIR = Path(__file__).resolve().parent.parent / "data"

# Pairs of letters that OCR confuses often: swapping one for the other is a small edit.
_CONFUSABLE = {
    frozenset(p) for p in (
        "li", "lt", "it", "ij", "lj", "tf", "ce", "co", "eo", "ao", "ae", "uv", "hb", "nh", "rn",
        "mn", "un", "gq", "ft", "il", "yv", "sz", "bd", "pq", "ec",
    )
}
# Thin letters that blur away or appear from nowhere.
_THIN = set("iltfrj")

SUBSTITUTE = 1.0
CHEAP_SUBSTITUTE = 0.4
INDEL = 1.0
THIN_INDEL = 0.6
TRANSPOSE = 1.0

_WORD_RE = re.compile(r"[A-Za-z]+")


def _max_cost(length: int) -> float:
    if length <= 2:
        return 0.0
    if length == 3:
        return 0.6
    if length <= 5:
        return 0.8  # two look-alike letters or one thin letter
    if length <= 8:
        return 1.6
    return 2.2


@lru_cache
def vocabulary() -> frozenset[str]:
    words: set[str] = set()
    for name in ("food_lexicon.txt", "ingredient_words.txt"):
        path = DATA_DIR / name
        if path.exists():
            for line in path.read_text(encoding="utf-8").splitlines():
                if line.startswith("#"):
                    continue
                words.update(w for w in line.lower().split() if w.isalpha())
    dictionary = json.loads((DATA_DIR / "allergen_dictionary.json").read_text(encoding="utf-8"))
    allergens = dictionary["allergens"]
    for entry in allergens.values() if isinstance(allergens, dict) else allergens:
        for key in ("terms", "primary_terms", "ambiguous", "aliases"):
            for term in entry.get(key) or []:
                words.update(_WORD_RE.findall(str(term).lower()))
    return frozenset(w for w in words if len(w) >= 2)


@lru_cache
def english_words() -> frozenset[str]:
    """Real English words. A misread that happens to be a real word (e.g. "Pearl") is left alone,
    because changing it could just as easily damage a correct word ("Pearl millet")."""
    path = DATA_DIR / "english_words.txt"
    if not path.exists():
        return frozenset()
    return frozenset(
        line.strip() for line in path.read_text(encoding="utf-8").splitlines() if line and not line.startswith("#")
    )


def _deletes(word: str, depth: int) -> set[str]:
    out = {word}
    frontier = {word}
    for _ in range(depth):
        nxt = set()
        for w in frontier:
            for i in range(len(w)):
                nxt.add(w[:i] + w[i + 1:])
        out |= nxt
        frontier = nxt
    return out


@lru_cache
def _delete_index() -> dict[str, tuple[str, ...]]:
    index: dict[str, set[str]] = {}
    for word in vocabulary():
        for d in _deletes(word, 2):
            index.setdefault(d, set()).add(word)
    return {k: tuple(v) for k, v in index.items()}


def _sub_cost(a: str, b: str) -> float:
    if a == b:
        return 0.0
    return CHEAP_SUBSTITUTE if frozenset((a, b)) in _CONFUSABLE else SUBSTITUTE


def _indel_cost(c: str) -> float:
    return THIN_INDEL if c in _THIN else INDEL


def ocr_distance(a: str, b: str) -> float:
    """Weighted Damerau-Levenshtein distance where typical OCR mistakes cost less."""
    rows, cols = len(a) + 1, len(b) + 1
    d = [[0.0] * cols for _ in range(rows)]
    for i in range(1, rows):
        d[i][0] = d[i - 1][0] + _indel_cost(a[i - 1])
    for j in range(1, cols):
        d[0][j] = d[0][j - 1] + _indel_cost(b[j - 1])
    for i in range(1, rows):
        for j in range(1, cols):
            best = min(
                d[i - 1][j] + _indel_cost(a[i - 1]),
                d[i][j - 1] + _indel_cost(b[j - 1]),
                d[i - 1][j - 1] + _sub_cost(a[i - 1], b[j - 1]),
            )
            if i > 1 and j > 1 and a[i - 1] == b[j - 2] and a[i - 2] == b[j - 1]:
                best = min(best, d[i - 2][j - 2] + TRANSPOSE)
            # "rn" read as "m" and similar two-for-one confusions
            if i > 1 and a[i - 2:i] in ("rn", "nn", "ri", "cl", "vv", "ii", "li") and b[j - 1] in "mmnduwh":
                pair = a[i - 2:i] + b[j - 1]
                if pair in ("rnm", "nnm", "rim", "cld", "vvw", "iiu", "lih", "iin"):
                    best = min(best, d[i - 2][j - 1] + CHEAP_SUBSTITUTE)
            if j > 1 and b[j - 2:j] in ("rn", "cl", "vv", "ii", "li") and a[i - 1] in "mdwuhn":
                pair = b[j - 2:j] + a[i - 1]
                if pair in ("rnm", "cld", "vvw", "iiu", "lih", "iin"):
                    best = min(best, d[i - 1][j - 2] + CHEAP_SUBSTITUTE)
            d[i][j] = best
    return d[-1][-1]


def best_correction(word: str) -> str | None:
    """The vocabulary word this OCR token most likely is, or None to leave it alone."""
    low = word.lower()
    vocab = vocabulary()
    if low in vocab or len(low) < 3 or low in english_words():
        return None
    limit = _max_cost(len(low))
    candidates: set[str] = set()
    index = _delete_index()
    for d in _deletes(low, 2):
        candidates.update(index.get(d, ()))
    scored = sorted((ocr_distance(low, c), c) for c in candidates if abs(len(c) - len(low)) <= 2)
    scored = [(cost, c) for cost, c in scored if cost <= limit + 1e-9]
    if not scored:
        return None
    if len(scored) > 1 and abs(scored[1][0] - scored[0][0]) < 1e-9:
        return None  # two equally good answers: don't guess
    return scored[0][1]


def _match_case(original: str, replacement: str) -> str:
    if original.isupper() and len(original) > 1:
        return replacement.upper()
    if original[0].isupper():
        return replacement.capitalize()
    return replacement


def _join_broken_words(text: str) -> str:
    """'ho ney' -> 'honey': two unknown pieces that together form a known word."""
    vocab = vocabulary()

    def join(m: re.Match) -> str:
        a, b = m.group(1), m.group(2)
        if a.lower() in vocab or b.lower() in vocab:
            return m.group(0)
        whole = (a + b).lower()
        return _match_case(a, whole) if whole in vocab and len(whole) >= 5 else m.group(0)

    return re.sub(r"\b([A-Za-z]{1,8}) ([A-Za-z]{1,8})\b", join, text)


def correct_text(text: str) -> tuple[str, int]:
    """Return the corrected text and how many words were changed."""
    changes = 0
    text = _join_broken_words(text)

    def fix(m: re.Match) -> str:
        nonlocal changes
        word = m.group(0)
        # Leave tokens glued to digits alone (codes like INS 150d, 503ii)
        start, end = m.span()
        if (start > 0 and text[start - 1].isdigit()) or (end < len(text) and text[end].isdigit()):
            return word
        fixed = best_correction(word)
        if fixed is None:
            return word
        changes += 1
        return _match_case(word, fixed)

    return _WORD_RE.sub(fix, text), changes
