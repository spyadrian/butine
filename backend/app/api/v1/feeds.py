from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy.orm import Session

from app.api.v1.papers import PaperOut
from app.api.v1.users import current_user
from app.db import get_session
from app.models import User
from app.services.match import matches

router = APIRouter()


class FeedPaperOut(PaperOut):
    headline: str | None  # one sentence to read in place of the title; null until written
    score: float  # cosine similarity with the prompt, the best among drawer_ids
    drawer_ids: list[int]  # the drawers that match the paper
    top_pick: bool  # a top pick of one of drawer_ids, see docs/adr/0006


@router.get("/drawers/{drawer_id}/feed")
def drawer_feed(
    drawer_id: int,
    user: Annotated[User, Depends(current_user)],
    session: Annotated[Session, Depends(get_session)],
    limit: Annotated[int, Query(ge=1, le=200)] = 50,
    offset: Annotated[int, Query(ge=0)] = 0,
) -> list[FeedPaperOut]:
    papers = matches(session, user, drawer_id, limit=limit, offset=offset)
    if papers is None:
        raise HTTPException(404, "drawer not found")
    return papers


@router.get("/feed")
def all_feed(
    user: Annotated[User, Depends(current_user)],
    session: Annotated[Session, Depends(get_session)],
    limit: Annotated[int, Query(ge=1, le=200)] = 50,
    offset: Annotated[int, Query(ge=0)] = 0,
) -> list[FeedPaperOut]:
    return matches(session, user, limit=limit, offset=offset)
