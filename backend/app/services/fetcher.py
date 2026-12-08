from dataclasses import asdict, dataclass
from datetime import UTC, datetime, timedelta

import httpx2
from sqlalchemy import select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.orm import Session

from app.models import Paper, Source
from app.services.feeds import FeedError, PaperEntry, parse_feed

FETCH_INTERVAL = timedelta(minutes=30)
MAX_BACKOFF = timedelta(hours=24)
MAX_FAILURES = 10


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
    stmt = insert(Paper).values([asdict(e) | {"source_id": source.id} for e in unique.values()])
    return len(session.execute(stmt.on_conflict_do_nothing().returning(Paper.id)).all())


def fetch_source(session: Session, client: httpx2.Client, source: Source) -> int:
    """Fetch one source; return how many papers were new."""
    headers = {}
    if source.etag:
        headers["If-None-Match"] = source.etag
    if source.last_modified:
        headers["If-Modified-Since"] = source.last_modified
    response = client.get(source.url, headers=headers)
    new = 0
    if response.status_code != 304:
        response.raise_for_status()
        new = insert_papers(session, source, parse_feed(source.kind, response.content))
        source.etag = response.headers.get("ETag")
        source.last_modified = response.headers.get("Last-Modified")
    source.consecutive_failures = 0
    source.next_fetch_at = datetime.now(UTC) + FETCH_INTERVAL
    return new


def record_failure(source: Source, error: Exception) -> None:
    """Back off exponentially, and give up on the source after MAX_FAILURES in a row."""
    source.consecutive_failures += 1
    source.last_error = f"{type(error).__name__}: {error}"
    backoff = FETCH_INTERVAL * 2 ** (source.consecutive_failures - 1)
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
        except (httpx2.HTTPError, FeedError) as error:
            record_failure(source, error)
            counts.errors += 1
        session.commit()
    return counts
