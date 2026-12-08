"""Cycle: one pass of the worker (fetch, purge, embed, headlines, top picks) and its record."""

import logging
import time
from datetime import UTC, datetime

import httpx2
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.config import (
    EMBED_BATCH_LIMIT,
    HEADLINE_BATCH_LIMIT,
    PAPER_RETENTION_DAYS,
    TOP_PICK_FULL_TEXT,
    TOP_PICK_READ_LIMIT,
)
from app.models import FetchCycle, Paper
from app.services.embeddings import Embed, embed_pending
from app.services.fetcher import fetch_due_sources
from app.services.headlines import pending_headlines, write_headlines
from app.services.llm import LLM
from app.services.purge import purge_fetch_cycles, purge_papers
from app.services.top_picks import read_top_picks


def _papers_without_embedding(session: Session) -> int:
    return session.scalar(select(func.count()).select_from(Paper).where(Paper.embedding.is_(None)))


def _write_headlines(session: Session, llm: LLM | None) -> tuple[int, int]:
    """Write the headlines due under the cap; return (written, errors). No LLM: skipped."""
    if llm is None:
        return 0, 0
    pending_before = pending_headlines(session)
    errors = 0
    try:
        write_headlines(session, llm, HEADLINE_BATCH_LIMIT)
    except Exception:
        logging.exception("writing headlines failed")
        session.rollback()  # headlines committed before the failure stay
        errors = 1
    return pending_before - pending_headlines(session), errors


def _read_top_picks(session: Session, client: httpx2.Client, llm: LLM | None) -> int:
    """Read the top picks due under the cap; return the errors. No LLM: skipped."""
    if llm is None:
        return 0
    try:
        read_top_picks(session, client, llm, TOP_PICK_READ_LIMIT, TOP_PICK_FULL_TEXT)
    except Exception:
        logging.exception("reading top picks failed")
        session.rollback()  # readings committed before the failure stay
        return 1
    return 0


def run_cycle(
    session: Session, client: httpx2.Client, embed: Embed, llm: LLM | None = None
) -> FetchCycle:
    """Fetch the due sources, purge, embed, write headlines, read top picks, then commit the
    cycle's record.

    An embedding failure, an LLM failure while writing headlines, and a failure (LLM or arXiv)
    while reading top picks count as one error each; what was done before it stays.
    Without an LLM (no API key), headlines and top picks are skipped and keep waiting.
    """
    started_at = datetime.now(UTC)
    start = time.monotonic()
    fetched = fetch_due_sources(session, client)
    purged = purge_papers(session, PAPER_RETENTION_DAYS)
    purge_fetch_cycles(session, PAPER_RETENTION_DAYS)
    session.commit()  # an embedding failure's rollback must not undo the purge
    errors = fetched.errors
    pending_before = _papers_without_embedding(session)
    try:
        embed_pending(session, embed, EMBED_BATCH_LIMIT)
    except Exception:
        logging.exception("embedding failed")
        session.rollback()  # chunks committed before the failure stay
        errors += 1
    pending = _papers_without_embedding(session)
    headlines_written, headline_errors = _write_headlines(session, llm)
    errors += headline_errors
    errors += _read_top_picks(session, client, llm)
    cycle = FetchCycle(
        started_at=started_at,
        duration_ms=round((time.monotonic() - start) * 1000),
        feeds_polled=fetched.feeds_polled,
        new_papers=fetched.new_papers,
        errors=errors,
        purged=purged,
        embedded_papers=pending_before - pending,
        pending_embeddings=pending,
        headlines_written=headlines_written,
        pending_headlines=pending_headlines(session),
    )
    session.add(cycle)
    session.commit()
    return cycle
