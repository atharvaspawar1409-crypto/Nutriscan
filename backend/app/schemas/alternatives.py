from pydantic import BaseModel


class AlternativeOut(BaseModel):
    code: str
    name: str
    brand: str | None = None
    image_url: str | None = None
    ingredients_text: str
    source_name: str
    source_url: str
    last_modified: int | None = None


class AlternativesResponse(BaseModel):
    query: str
    checked_count: int
    alternatives: list[AlternativeOut]
    note: str
