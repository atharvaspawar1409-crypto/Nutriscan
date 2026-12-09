"""Safe alternatives: real products from Open Food Facts that suit an allergy profile.

Open Food Facts (https://world.openfoodfacts.org) is a free, open, crowd-sourced database of
food products. Nothing here is invented: every product returned is a real record with its
ingredient list, and links back to its page so the user can check it.

A product is only suggested when all checks pass for every allergen in the profile:
1. its Open Food Facts allergen and trace tags don't list the allergen, and
2. it has an English ingredient list (the allergen dictionary is English), and
3. NutriScan's own allergen detector finds nothing (definite, uncertain or "may contain")
   in its ingredient list.
Records can be out of date or incomplete, so the app always tells the user to check the pack.
"""

from __future__ import annotations

import logging
import re
import time
from dataclasses import dataclass

import httpx

from app.services.allergen_detector import COMMON_WORDS, analyze_text
from app.services.ingredient_parser import _known_words

logger = logging.getLogger(__name__)

SEARCH_URL = "https://search.openfoodfacts.org/search"
PRODUCT_PAGE = "https://world.openfoodfacts.org/product/{code}"
SOURCE_NAME = "Open Food Facts"
USER_AGENT = "NutriScan/1.0 (allergen label scanner; student project)"
FIELDS = ",".join([
    "code", "product_name", "product_name_en", "brands", "categories_tags", "allergens_tags",
    "traces_tags", "ingredients_text", "ingredients_text_en", "lang", "image_front_small_url", "last_modified_t",
])
FETCH_SIZE = 60  # candidates fetched; many are filtered out
CACHE_SECONDS = 600

# NutriScan allergen keys -> Open Food Facts allergen tags
OFF_TAGS: dict[str, set[str]] = {
    "peanuts": {"en:peanuts"},
    "milk": {"en:milk"},
    "eggs": {"en:eggs"},
    "soy": {"en:soybeans"},
    "wheat": {"en:gluten", "en:wheat"},
    "gluten": {"en:gluten"},
    "tree_nuts": {"en:nuts"},
    "fish": {"en:fish"},
    "shellfish": {"en:crustaceans", "en:molluscs"},
    "sesame": {"en:sesame-seeds"},
    "mustard": {"en:mustard"},
    "celery": {"en:celery"},
    "lupin": {"en:lupin"},
    "sulphites": {"en:sulphur-dioxide-and-sulphites"},
}


class ProductLookupError(Exception):
    """The product database could not be reached or returned something unusable."""


@dataclass
class Alternative:
    code: str
    name: str
    brand: str | None
    image_url: str | None
    ingredients_text: str
    source_name: str
    source_url: str
    last_modified: int | None  # unix seconds, when the record was last edited


@dataclass
class AlternativesResult:
    query: str
    checked_count: int  # products with an ingredient list that were checked
    alternatives: list[Alternative]


_cache: dict[str, tuple[float, list[dict]]] = {}


def _text(value) -> str:
    if isinstance(value, list):
        return ", ".join(str(v) for v in value if v)
    return str(value or "").strip()


def _fetch(query: str, client: httpx.Client | None = None) -> list[dict]:
    key = query.lower()
    hit = _cache.get(key)
    if hit and time.monotonic() - hit[0] < CACHE_SECONDS:
        return hit[1]
    params = {"q": query, "page_size": FETCH_SIZE, "fields": FIELDS, "langs": "en"}
    try:
        if client is None:
            with httpx.Client(timeout=15, headers={"User-Agent": USER_AGENT}) as c:
                res = c.get(SEARCH_URL, params=params)
        else:
            res = client.get(SEARCH_URL, params=params)
        res.raise_for_status()
        hits = res.json().get("hits")
    except (httpx.HTTPError, ValueError) as exc:
        logger.warning("Open Food Facts search failed: %s", type(exc).__name__)
        raise ProductLookupError("The product database could not be reached.") from exc
    if not isinstance(hits, list):
        raise ProductLookupError("The product database returned an unexpected answer.")
    _cache[key] = (time.monotonic(), hits)
    return hits


ENGLISH_WORD_SHARE = 0.35
_EXTRA_ENGLISH = {
    "and", "with", "from", "contains", "may", "less", "than", "per", "cent", "added", "natural", "flavour",
    "flavor", "flavours", "flavors", "colour", "color", "oil", "oils", "water", "salt", "sugar", "flour",
    "syrup", "starch", "acid", "sodium", "potassium", "vegetable", "corn", "milled", "crushed", "grains",
    "molasses", "cocoa", "vanilla", "powder", "reduced", "iron", "zinc", "oxide", "palm", "kernel",
    "sunflower", "rapeseed", "canola", "coconut", "cane", "raw", "organic", "seeds", "seed", "beans", "bean",
}


def _english_vocab() -> frozenset[str]:
    return frozenset(_known_words() | COMMON_WORDS | _EXTRA_ENGLISH)


def _english_ingredients(product: dict) -> str:
    """The English ingredient list, or "" when there isn't one.

    NutriScan's allergen dictionary is English, so a list in another language could hide an
    allergen (e.g. German "Erdnüsse" = peanuts). Such products are never suggested."""
    text = _text(product.get("ingredients_text_en"))
    if not text and str(product.get("lang") or "").lower() == "en":
        text = _text(product.get("ingredients_text"))
    letters = [c for c in text if c.isalpha()]
    if not letters or sum(1 for c in letters if not c.isascii()) / len(letters) > 0.02:
        return ""  # accented or non-Latin letters: probably not English after all
    # Records are sometimes filed under the wrong language, so also require that most words
    # are recognisable English food words.
    words = [w for w in re.findall(r"[a-z]{3,}", text.lower())]
    if not words:
        return ""
    vocab = _english_vocab()
    if sum(1 for w in words if w in vocab or w.rstrip("s") in vocab) / len(words) < ENGLISH_WORD_SHARE:
        return ""
    return text


def _brand(value) -> str | None:
    """Brands come either as text ("Kellogg's, Kellogg") or as tags (["xx:kellogg-s"])."""
    first = value[0] if isinstance(value, list) and value else value
    raw = str(first or "").split(",")[0].strip()
    if not raw:
        return None
    if ":" in raw[:4]:  # tag form, e.g. "xx:food-club"
        raw = raw.split(":", 1)[1].replace("-", " ").strip().title()
    return raw or None


def _conflicts_by_tags(product: dict, allergens: list[str]) -> bool:
    tags = {str(t).lower() for t in (product.get("allergens_tags") or []) + (product.get("traces_tags") or [])}
    return any(OFF_TAGS.get(a, set()) & tags for a in allergens)


def _conflicts_by_ingredients(ingredients: str, allergens: list[str]) -> bool:
    result = analyze_text(ingredients, allergens, source="manual")
    if result.detected or result.uncertain:
        return True
    return any(p.selected_allergens or p.unclear for p in result.precautionary_statements)


def find_alternatives(query: str, allergens: list[str], limit: int = 20,
                      client: httpx.Client | None = None) -> AlternativesResult:
    query = " ".join(query.split())[:80]
    allergens = [a.strip().lower() for a in allergens if a and a.strip()]
    hits = _fetch(query, client)
    out: list[Alternative] = []
    checked = 0
    seen: set[str] = set()
    for p in hits:
        name = _text(p.get("product_name_en") or p.get("product_name"))
        ingredients = _english_ingredients(p)
        code = _text(p.get("code"))
        if not name or not code or len(ingredients) < 10:
            continue  # no English ingredient list = nothing we can check = never suggested
        dedupe = (name + "|" + ingredients).lower()
        if dedupe in seen:
            continue
        seen.add(dedupe)
        checked += 1
        if _conflicts_by_tags(p, allergens) or _conflicts_by_ingredients(ingredients, allergens):
            continue
        out.append(Alternative(
            code=code,
            name=name,
            brand=_brand(p.get("brands")),
            image_url=_text(p.get("image_front_small_url")) or None,
            ingredients_text=ingredients,
            source_name=SOURCE_NAME,
            source_url=PRODUCT_PAGE.format(code=code),
            last_modified=int(p["last_modified_t"]) if str(p.get("last_modified_t") or "").isdigit() else None,
        ))
        if len(out) >= limit:
            break
    return AlternativesResult(query=query, checked_count=checked, alternatives=out)
