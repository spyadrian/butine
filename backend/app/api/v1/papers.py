from datetime import datetime
from typing import Annotated

from fastapi import APIRouter, Depends, Query
from pydantic import BaseModel
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.db import get_session
from app.models import NEWEST_FIRST, PAPER_COLUMNS, Source

router = APIRouter()


class PaperOut(BaseModel):
    external_id: str
    title: str
    authors: list[str]
    abstract: str
    categories: list[str]
    primary_category: str  # "cs.AR"; empty for a paper received before the arXiv API
    affiliation: str | None  # the first author's, when arXiv gives it
    link: str
    published_at: datetime | None
    fetched_at: datetime
    source: str


@router.get("/papers")
def list_papers(
    session: Annotated[Session, Depends(get_session)],
    limit: Annotated[int, Query(ge=1, le=200)] = 50,
    offset: Annotated[int, Query(ge=0)] = 0,
    source: str = None,  # not `| None`: see current_user
) -> list[PaperOut]:
    query = select(*PAPER_COLUMNS).join(Source).order_by(*NEWEST_FIRST).limit(limit).offset(offset)
    if source is not None:
        # shortcut: matches only the first source that listed the paper, add a
        # paper_sources link table if cross-listed papers must show in every archive.
        query = query.where(Source.slug == source)
    return session.execute(query).mappings().all()
