"""Top picks read in full: their key figures, affiliation and code, never their text (ADR 0016)."""

from dataclasses import asdict
from datetime import UTC, datetime

import httpx2
from sqlalchemy import exists, select, update
from sqlalchemy.orm import Session

from app.config import TOP_PICK_THRESHOLD
from app.models import NEWEST_FIRST, Match, Paper
from app.services.arxiv import read_full_text
from app.services.llm import LLM
from app.services.plan import active_drawers

# A paper waits to be read once it is a top pick of an active drawer, whatever its other matches.
_WAITING = Paper.top_pick_read_at.is_(None) & exists().where(
    Match.paper_id == Paper.id,
    Match.score >= TOP_PICK_THRESHOLD,
    Match.drawer_id.in_(active_drawers()),
)


def read_top_picks(
    session: Session, client: httpx2.Client, llm: LLM, limit: int, full_text: bool = True
) -> int:
    """Read up to `limit` top picks, newest first; return how many were read.

    With `full_text`, each one's HTML version is fetched through `client` and kept in memory
    only; a paper without one is marked read, without key figures. Without it, the LLM reads
    the abstract alone. Each reading is committed at once, so a failure (raised, by arXiv or
    the LLM) keeps those already read; an answer off format leaves the paper for next pass.
    """
    papers = session.execute(
        select(Paper.id, Paper.external_id, Paper.title, Paper.abstract)
        .where(_WAITING)
        .order_by(*NEWEST_FIRST)
        .limit(limit)
    ).all()
    read = 0
    for paper_id, external_id, title, abstract in papers:
        values: dict = {"top_pick_read_at": datetime.now(UTC)}
        text = read_full_text(client, external_id) if full_text else None
        if full_text and text is None:
            values["key_figures"] = []  # no HTML version: nothing more to learn
        else:
            reading = llm.read_top_pick(title, abstract, text)
            if reading is None:
                continue
            values["key_figures"] = [asdict(figure) for figure in reading.key_figures]
            values["has_code"] = reading.has_code
            if reading.affiliation is not None:
                values["affiliation"] = reading.affiliation
        session.execute(update(Paper).where(Paper.id == paper_id).values(**values))
        session.commit()
        read += 1
    return read
