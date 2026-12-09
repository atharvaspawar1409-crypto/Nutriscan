"""Loads and validates the allergen reference dictionary (app/data/allergen_dictionary.json).

To add a new allergen or synonym, edit the JSON file only. All terms are normalised
with the same function used for label text, so spelling/punctuation stay consistent.
"""

from __future__ import annotations

import json
import re
from dataclasses import dataclass, field
from functools import lru_cache
from pathlib import Path

from pydantic import BaseModel, Field

from app.services.ingredient_parser import normalize_text

DICTIONARY_PATH = Path(__file__).resolve().parent.parent / "data" / "allergen_dictionary.json"


class _AmbiguousEntry(BaseModel):
    term: str
    reason: str
    unless: list[str] = Field(default_factory=list)


class _AllergenEntry(BaseModel):
    key: str = Field(pattern=r"^[a-z_]+$")
    name: str
    common: bool = False
    description: str = ""
    aliases: list[str] = Field(default_factory=list)
    primary_terms: list[str] = Field(default_factory=list)
    terms: list[str] = Field(min_length=1)
    notes: dict[str, str] = Field(default_factory=dict)
    ambiguous: list[_AmbiguousEntry] = Field(default_factory=list)
    exclusions: list[str] = Field(default_factory=list)


class _DictionaryFile(BaseModel):
    version: str
    description: str = ""
    allergens: list[_AllergenEntry]


def term_pattern(term: str, allow_plural: bool = True) -> re.Pattern[str]:
    """Whole-word, whole-phrase regex. 'milk' matches 'milk' and 'milks' but never 'buttermilk'."""
    words = term.split()
    body = r"\s+".join(re.escape(w) for w in words)
    plural = r"(?:e?s)?" if allow_plural and words and words[-1][-1:].isalpha() else ""
    return re.compile(rf"(?<![a-z0-9]){body}{plural}(?![a-z0-9])")


@dataclass
class AmbiguousTerm:
    term: str
    reason: str
    pattern: re.Pattern[str]
    unless: list[re.Pattern[str]]


@dataclass
class Allergen:
    key: str
    name: str
    common: bool
    description: str
    aliases: list[str]
    primary_terms: set[str]
    terms: list[str]  # sorted longest first
    patterns: dict[str, re.Pattern[str]]
    notes: dict[str, str]
    ambiguous: list[AmbiguousTerm]
    exclusions: list[re.Pattern[str]]
    custom: bool = False
    words: set[str] = field(default_factory=set)


def build_custom_allergen(text: str) -> Allergen:
    """A user-entered allergen that isn't in the dictionary: matched literally as a whole phrase."""
    term = normalize_text(text)
    return Allergen(
        key=f"custom:{term}",
        name=text.strip(),
        common=False,
        description="Custom allergen entered by the user.",
        aliases=[term],
        primary_terms={term},
        terms=[term],
        patterns={term: term_pattern(term)},
        notes={},
        ambiguous=[],
        exclusions=[term_pattern(f"{term} free", allow_plural=False)],
        custom=True,
        words=set(term.split()),
    )


class AllergenDictionary:
    def __init__(self, entries: list[_AllergenEntry], version: str) -> None:
        self.version = version
        self.allergens: dict[str, Allergen] = {}
        self._alias_index: dict[str, str] = {}
        for entry in entries:
            terms = sorted({normalize_text(t) for t in entry.terms}, key=len, reverse=True)
            allergen = Allergen(
                key=entry.key,
                name=entry.name,
                common=entry.common,
                description=entry.description,
                aliases=[normalize_text(a) for a in entry.aliases],
                primary_terms={normalize_text(t) for t in entry.primary_terms},
                terms=terms,
                patterns={t: term_pattern(t) for t in terms},
                notes={normalize_text(k): v for k, v in entry.notes.items()},
                ambiguous=[
                    AmbiguousTerm(
                        term=normalize_text(a.term),
                        reason=a.reason,
                        pattern=term_pattern(normalize_text(a.term)),
                        unless=[term_pattern(normalize_text(u), allow_plural=False) for u in a.unless],
                    )
                    for a in entry.ambiguous
                ],
                exclusions=[term_pattern(normalize_text(x)) for x in entry.exclusions],
                words={w for t in terms for w in t.split()},
            )
            self.allergens[entry.key] = allergen
            for alias in [entry.key.replace("_", " "), normalize_text(entry.name), *allergen.aliases]:
                self._alias_index.setdefault(alias, entry.key)

        # Every word that is a known term anywhere; used to keep fuzzy matching conservative.
        self.known_words: set[str] = set()
        for allergen in self.allergens.values():
            self.known_words |= allergen.words
            for amb in allergen.ambiguous:
                self.known_words |= set(amb.term.split())

    def resolve(self, user_input: str) -> Allergen | None:
        """Map what the user typed ('Groundnut', 'dairy', 'Tree nuts') to a dictionary allergen."""
        text = normalize_text(user_input)
        if not text:
            return None
        candidates = [text]
        if text.endswith("es"):
            candidates.append(text[:-2])
        if text.endswith("s"):
            candidates.append(text[:-1])
        candidates.extend([text + "s", text.replace(" allergy", "")])
        for candidate in candidates:
            key = self._alias_index.get(candidate)
            if key:
                return self.allergens[key]
        # Fall back to a definite term that belongs to exactly one allergen ("mustard oil" -> Mustard).
        owners = [a for a in self.allergens.values() if any(c in a.terms for c in candidates)]
        if len(owners) == 1:
            return owners[0]
        return None

    def resolve_or_custom(self, user_input: str) -> Allergen:
        return self.resolve(user_input) or build_custom_allergen(user_input)


@lru_cache
def get_dictionary() -> AllergenDictionary:
    raw = json.loads(DICTIONARY_PATH.read_text(encoding="utf-8"))
    parsed = _DictionaryFile.model_validate(raw)
    return AllergenDictionary(parsed.allergens, parsed.version)
