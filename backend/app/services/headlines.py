"""Headlines: the queue of matched papers still without one, written by the LLM."""

from sqlalchemy.orm import Session

from app.config import MATCH_THRESHOLD
from app.models import Paper
from app.services.llm import LLM
from app.services.paper_queue import PaperQueue, Pass

# A paper waits for a headline once an active drawer keeps it; the matches recorded before
# headlines existed join the same queue.
HEADLINES = PaperQueue(
    "writing headlines", Paper.headline.is_(None), MATCH_THRESHOLD, Paper.headline_rejections
)


def pending_headlines(session: Session) -> int:
    return HEADLINES.pending(session)


def write_headlines(session: Session, llm: LLM, limit: int) -> Pass:
    """Write up to `limit` headlines, newest papers first.

    Each is committed at once, so a provider failure keeps those already written.
    An answer off format is dropped and the paper stays in the queue for the next pass, up to
    OFF_FORMAT_LIMIT of them.
    """

    def write(title: str, abstract: str) -> dict | None:
        headline = llm.write_headline(title, abstract)
        return {"headline": headline} if headline is not None else None

    return HEADLINES.work_through(session, (Paper.title, Paper.abstract), limit, write)
