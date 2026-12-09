"""Safe alternatives from Open Food Facts. The network is replaced by a fake server, so these
tests are offline and check that only suitable products with English ingredient lists survive."""

import httpx
import pytest

from app.services import product_lookup as pl


def product(code, name, ingredients, allergens=(), traces=(), lang="en", en=True, brands="Acme"):
    p = {"code": code, "product_name": name, "brands": brands, "allergens_tags": list(allergens),
         "traces_tags": list(traces), "lang": lang, "last_modified_t": 1700000000}
    p["ingredients_text_en" if en else "ingredients_text"] = ingredients
    return p


HITS = [
    product("1", "Plain rice crackers", "Rice flour, sunflower oil, salt."),
    product("2", "Butter cookies", "Wheat flour, butter, sugar, salt.", allergens=["en:gluten", "en:milk"]),
    # Tags are missing, but the ingredients name milk: our own check must catch it
    product("3", "Cream crackers", "Wheat flour, palm oil, skimmed milk powder, salt."),
    product("4", "Oat bars", "Oats, sugar, sunflower oil. May contain milk.", traces=[]),
    product("5", "Seed bars", "Sunflower seeds, rice syrup, salt.", traces=["en:milk"]),
    product("6", "Erdnuss Kekse", "100% Erdnüsse", lang="de", en=False),
    product("7", "Mislabelled", "ziarna kukurydzy, cukier, melasa z trzciny", lang="en"),
    product("8", "No ingredients", ""),
    product("9", "Plain rice crackers", "Rice flour, sunflower oil, salt."),  # duplicate record
    product("10", "Corn chips", "Corn, sunflower oil, salt.", brands=["xx:food-club"]),
]


@pytest.fixture(autouse=True)
def clear_cache():
    pl._cache.clear()
    yield
    pl._cache.clear()


def fake_client(hits=HITS, status=200, seen=None):
    def handler(request: httpx.Request) -> httpx.Response:
        if seen is not None:
            seen.append(request)
        if status != 200:
            return httpx.Response(status)
        return httpx.Response(200, json={"hits": hits})
    return httpx.Client(transport=httpx.MockTransport(handler))


def test_only_products_that_pass_every_check_are_suggested():
    result = pl.find_alternatives("crackers", ["milk"], client=fake_client())
    names = [a.name for a in result.alternatives]
    assert names == ["Plain rice crackers", "Corn chips"]


def test_each_suggestion_links_to_its_source_record():
    alt = pl.find_alternatives("crackers", ["milk"], client=fake_client()).alternatives[0]
    assert alt.source_name == "Open Food Facts"
    assert alt.source_url == "https://world.openfoodfacts.org/product/1"
    assert alt.ingredients_text == "Rice flour, sunflower oil, salt."


def test_brand_tags_are_made_readable():
    alts = pl.find_alternatives("crackers", ["milk"], client=fake_client()).alternatives
    assert {a.name: a.brand for a in alts} == {"Plain rice crackers": "Acme", "Corn chips": "Food Club"}


def test_records_without_an_english_ingredient_list_are_never_suggested():
    result = pl.find_alternatives("snacks", ["peanuts"], client=fake_client())
    names = {a.name for a in result.alternatives}
    assert "Erdnuss Kekse" not in names
    assert "Mislabelled" not in names
    assert "No ingredients" not in names


def test_wheat_allergy_uses_open_food_facts_gluten_tag():
    hits = [product("1", "Biscuits", "Flour, sugar.", allergens=["en:gluten"])]
    assert pl.find_alternatives("biscuits", ["wheat"], client=fake_client(hits)).alternatives == []


def test_custom_allergen_is_checked_in_the_ingredients():
    hits = [product("1", "Kiwi bar", "Dates, kiwi, oats."), product("2", "Date bar", "Dates, oats.")]
    names = [a.name for a in pl.find_alternatives("bars", ["kiwi"], client=fake_client(hits)).alternatives]
    assert names == ["Date bar"]


def test_query_is_sent_and_results_are_cached():
    seen = []
    client = fake_client(seen=seen)
    pl.find_alternatives("  rice   crackers ", ["milk"], client=client)
    pl.find_alternatives("Rice Crackers", ["eggs"], client=client)
    assert len(seen) == 1
    assert seen[0].url.params["q"] == "rice crackers"


def test_unreachable_database_raises_lookup_error():
    with pytest.raises(pl.ProductLookupError):
        pl.find_alternatives("crackers", ["milk"], client=fake_client(status=503))


def test_endpoint_returns_alternatives_with_a_safety_note(client, monkeypatch):
    monkeypatch.setattr("app.api.routes.alternatives.find_alternatives",
                        lambda q, a: pl.find_alternatives(q, a, client=fake_client()))
    res = client.get("/api/alternatives", params={"q": "crackers", "allergens": "milk"})
    assert res.status_code == 200
    body = res.json()
    assert [a["name"] for a in body["alternatives"]] == ["Plain rice crackers", "Corn chips"]
    assert "check the packaging" in body["note"]


def test_endpoint_reports_an_unreachable_database_clearly(client, monkeypatch):
    def fail(q, a):
        raise pl.ProductLookupError("down")
    monkeypatch.setattr("app.api.routes.alternatives.find_alternatives", fail)
    res = client.get("/api/alternatives", params={"q": "crackers", "allergens": "milk"})
    assert res.status_code == 502
    assert res.json()["error"]["code"] == "product_lookup_failed"


def test_endpoint_requires_sign_in(anon_client):
    c, _ = anon_client
    assert c.get("/api/alternatives", params={"q": "crackers"}).status_code == 401
