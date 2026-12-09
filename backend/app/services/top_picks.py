"""Top picks read in full: their key figures, affiliation and code, never their text (ADR 0016)."""

from dataclasses import asdict
from datetime import UTC, datetime

import httpx2
from sqlalchemy.orm import Session

from app.config import TOP_PICK_THRESHOLD
from app.models import Paper
from app.services.arxiv import read_full_text
from app.services.llm import LLM
from app.services.paper_queue import PaperQueue, Pass

# A paper waits to be read once it is a top pick of an active drawer, whatever its other matches.
TOP_PICKS = PaperQueue(
    "reading top picks",
    Paper.top_pick_read_at.is_(None),
    TOP_PICK_THRESHOLD,
    Paper.top_pick_rejections,
)


def read_top_picks(
    session: Session, client: httpx2.Client, llm: LLM, limit: int, full_text: bool = True
) -> Pass:
    """Read up to `limit` top picks, newest first.

    With `full_text`, each one's HTML version is fetched through `client` and kept in memory
    only; a paper without one is marked read, without key figures. Without it, the LLM reads
    the abstract alone. Each reading is committed at once, so a failure (by arXiv or the LLM)
    keeps those already read; an answer off format leaves the paper for next pass, up to
    OFF_FORMAT_LIMIT of them.
    """

    def read(external_id: str, title: str, abstract: str) -> dict | None:
        values: dict = {"top_pick_read_at": datetime.now(UTC)}
        text = read_full_text(client, external_id) if full_text else None
        if full_text and text is None:
            values["key_figures"] = []  # no HTML version: nothing more to learn
            return values
        reading = llm.read_top_pick(title, abstract, text)
        if reading is None:
            return None
        values["key_figures"] = [asdict(figure) for figure in reading.key_figures]
        values["has_code"] = reading.has_code
        if reading.affiliation is not None:
            values["affiliation"] = reading.affiliation
        return values

    columns = (Paper.external_id, Paper.title, Paper.abstract)
    return TOP_PICKS.work_through(session, columns, limit, read)
