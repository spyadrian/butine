from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import AwareDatetime, BaseModel
from sqlalchemy.orm import Session

from app.api.v1.papers import PaperOut
from app.api.v1.users import current_user
from app.db import get_session
from app.models import User
from app.services.match import matches

router = APIRouter()


class KeyFigureOut(BaseModel):
    value: str  # "93.4%"
    label: str  # "top-1 accuracy on ImageNet"


class FeedPaperOut(PaperOut):
    headline: str | None  # one sentence to read in place of the title; null until written
    score: float  # cosine similarity with the prompt, the best among drawer_ids
    drawer_ids: list[int]  # the drawers that match the paper
    top_pick: bool  # a top pick of one of drawer_ids, see docs/adr/0006
    lead: bool  # in the section that opens the feed: a top pick submitted within 24h of as_of
    # Read from a top pick's full text (docs/adr/0016), which also gives its affiliation.
    key_figures: list[KeyFigureOut]  # at most two; [] until read, or without a telling number
    has_code: bool | None  # whether it links to its code; null until read, or unknown


# The time a read of the feed is made at, the same for each of its pages: the lead section
# then stays the same and the pages neither repeat nor skip a paper. Now when left out.
# Not `| None`: see current_user.
AsOf = Annotated[AwareDatetime, Query()]


@router.get("/drawers/{drawer_id}/feed")
def drawer_feed(
    drawer_id: int,
    user: Annotated[User, Depends(current_user)],
    session: Annotated[Session, Depends(get_session)],
    limit: Annotated[int, Query(ge=1, le=200)] = 50,
    offset: Annotated[int, Query(ge=0)] = 0,
    as_of: AsOf = None,
) -> list[FeedPaperOut]:
    papers = matches(session, user, drawer_id, limit=limit, offset=offset, as_of=as_of)
    if papers is None:
        raise HTTPException(404, "drawer not found")
    return papers


@router.get("/feed")
def all_feed(
    user: Annotated[User, Depends(current_user)],
    session: Annotated[Session, Depends(get_session)],
    limit: Annotated[int, Query(ge=1, le=200)] = 50,
    offset: Annotated[int, Query(ge=0)] = 0,
    as_of: AsOf = None,
) -> list[FeedPaperOut]:
    return matches(session, user, limit=limit, offset=offset, as_of=as_of)
