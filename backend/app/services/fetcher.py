from dataclasses import dataclass
from datetime import UTC, datetime, timedelta

import httpx2
from sqlalchemy import select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.orm import Session

from app.config import BACKFILL_DAYS
from app.models import Paper, Source
from app.services.arxiv import API_URL, ArxivError, PaperEntry, parse_atom

FETCH_INTERVAL = timedelta(hours=3)
# A later read goes back this far before the watermark, for papers arXiv indexes late.
OVERLAP = timedelta(days=1)
PAGE_SIZE = 2000  # the API's most per page
MAX_START = 10_000  # the API answers 500 from this offset on
FIRST_BACKOFF = timedelta(minutes=30)
MAX_BACKOFF = timedelta(hours=24)
MAX_FAILURES = 10
KIND = "arxiv"  # the only kind read; a former bioRxiv source must not be sent to arXiv


class UnknownKind(Exception):
    pass


@dataclass
class FetchCounts:
    feeds_polled: int = 0
    new_papers: int = 0
    errors: int = 0


def insert_papers(session: Session, source: Source, entries: list[PaperEntry]) -> int:
    """Insert the papers not known yet; a known one is never rewritten (ADR 0015).

    Return how many were new.
    """
    # One row per id: Postgres refuses to insert the same row twice in one statement.
    unique = {e.external_id: e for e in entries}
    if not unique:
        return 0
    rows = [
        {
            "external_id": e.external_id,
            "source_id": source.id,
            "title": e.title,
            "authors": e.authors,
            "abstract": e.abstract,
            "categories": e.categories,
            "primary_category": e.primary_category,
            "comment": e.comment,
            "affiliation": e.affiliation,
            "link": e.link,
            "published_at": e.published_at,
        }
        for e in unique.values()
    ]
    stmt = insert(Paper).values(rows).on_conflict_do_nothing().returning(Paper.id)
    return len(session.execute(stmt).all())


def _minute(moment: datetime) -> str:
    return moment.astimezone(UTC).strftime("%Y%m%d%H%M")


def read_since(client: httpx2.Client, query: str, since: datetime) -> list[PaperEntry]:
    """Every paper of the query first submitted since then, newest first, page after page."""
    entries: list[PaperEntry] = []
    until = datetime.now(UTC) + timedelta(days=1)
    start = 0
    while True:
        params = {
            "search_query": f"{query} AND submittedDate:[{_minute(since)} TO {_minute(until)}]",
            "sortBy": "submittedDate",
            "sortOrder": "descending",
            "start": start,
            "max_results": PAGE_SIZE,
        }
        response = client.get(API_URL, params=params)
        response.raise_for_status()
        page = parse_atom(response.content)
        entries += page.entries
        if start + PAGE_SIZE >= page.total:
            return entries
        if not page.entries:
            raise ArxivError(f"empty page at {start} of {page.total}")
        start += PAGE_SIZE
        if start >= MAX_START:
            # Go on from the oldest paper read, in a date range that starts again at 0.
            until = min(e.published_at for e in page.entries)
            start = 0


def fetch_source(session: Session, client: httpx2.Client, source: Source) -> int:
    """Read one source since its watermark, or BACKFILL_DAYS back; return how many were new."""
    if source.kind != KIND:
        raise UnknownKind(f"no reader for kind {source.kind!r}")
    now = datetime.now(UTC)
    if source.last_submitted_at is None:
        since = now - timedelta(days=BACKFILL_DAYS)
    else:
        since = source.last_submitted_at - OVERLAP
    entries = read_since(client, source.query, since)
    new = insert_papers(session, source, entries)
    # Only now that the whole read went through.
    dates = [e.published_at for e in entries]
    if source.last_submitted_at is not None:
        dates.append(source.last_submitted_at)
    source.last_submitted_at = max(dates, default=None)
    source.consecutive_failures = 0
    source.next_fetch_at = now + FETCH_INTERVAL
    return new


def record_failure(source: Source, error: Exception) -> None:
    """Back off exponentially, and give up on the source after MAX_FAILURES in a row."""
    source.consecutive_failures += 1
    source.last_error = f"{type(error).__name__}: {error}"
    backoff = FIRST_BACKOFF * 2 ** (source.consecutive_failures - 1)
    source.next_fetch_at = datetime.now(UTC) + min(backoff, MAX_BACKOFF)
    if source.consecutive_failures >= MAX_FAILURES:
        source.active = False


def fetch_due_sources(session: Session, client: httpx2.Client) -> FetchCounts:
    """Fetch every active source that is due, committing after each one; return counts."""
    due = session.scalars(
        select(Source)
        .where(Source.active, Source.next_fetch_at <= datetime.now(UTC))
        .order_by(Source.id)
    ).all()
    counts = FetchCounts(feeds_polled=len(due))
    for source in due:
        try:
            # Savepoint: a failure undoes only this source's partial writes.
            with session.begin_nested():
                new = fetch_source(session, client, source)
            counts.new_papers += new
        except (httpx2.HTTPError, ArxivError, UnknownKind) as error:
            record_failure(source, error)
            counts.errors += 1
        session.commit()
    return counts
