"""Headlines: the queue of matched papers still without one, written by the LLM."""

from sqlalchemy import exists, func, select, update
from sqlalchemy.orm import Session

from app.config import MATCH_THRESHOLD
from app.models import NEWEST_FIRST, Match, Paper
from app.services.llm import LLM
from app.services.plan import active_drawers

# A paper waits for a headline once an active drawer keeps it; the matches recorded before headlines
# existed join the same queue.
_WAITING = Paper.headline.is_(None) & exists().where(
    Match.paper_id == Paper.id,
    Match.score >= MATCH_THRESHOLD,
    Match.drawer_id.in_(active_drawers()),
)


def pending_headlines(session: Session) -> int:
    return session.scalar(select(func.count()).select_from(Paper).where(_WAITING))


def write_headlines(session: Session, llm: LLM, limit: int) -> int:
    """Write up to `limit` headlines, newest papers first; return how many were written.

    Each is committed at once, so a provider failure (raised) keeps those already written.
    An answer off format is dropped and the paper stays in the queue for the next pass.
    """
    papers = session.execute(
        select(Paper.id, Paper.title, Paper.abstract)
        .where(_WAITING)
        .order_by(*NEWEST_FIRST)
        .limit(limit)
    ).all()
    written = 0
    for paper_id, title, abstract in papers:
        headline = llm.write_headline(title, abstract)
        if headline is None:
            continue
        session.execute(update(Paper).where(Paper.id == paper_id).values(headline=headline))
        session.commit()
        written += 1
    return written
