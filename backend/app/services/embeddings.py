from collections.abc import Callable, Iterable, Sequence

from sqlalchemy import select, update
from sqlalchemy.orm import Session

from app.models import Drawer, Paper
from app.services.match import (
    normalize,
    paper_text,
    record_drawer_matches,
    record_paper_matches,
)

COMMIT_EVERY = 100  # papers; ~15 s of embedding on CPU

Embed = Callable[[list[str]], Iterable[Sequence[float]]]


def _store(session: Session, model: type[Paper | Drawer], rows, embed: Embed) -> None:
    """Embed (id, text) rows, normalized by Match, record their matches, then commit."""
    if not rows:
        return
    vectors = embed([text for _, text in rows])
    for (row_id, _), vector in zip(rows, vectors, strict=True):
        # UPDATE … WHERE id: a drawer deleted meanwhile by the API is simply skipped.
        session.execute(update(model).where(model.id == row_id).values(embedding=normalize(vector)))
    # Same commit: a drawer is never ready without its matches.
    record = record_paper_matches if model is Paper else record_drawer_matches
    record(session, [row_id for row_id, _ in rows])
    session.commit()


def _embed_drawers(session: Session, embed: Embed) -> None:
    rows = session.execute(select(Drawer.id, Drawer.prompt).where(Drawer.embedding.is_(None))).all()
    _store(session, Drawer, rows, embed)


def embed_pending(session: Session, embed: Embed, batch_limit: int) -> int:
    """Embed every pending drawer, then up to batch_limit pending papers, newest first.

    Return the number of papers embedded.
    """
    _embed_drawers(session, embed)
    papers = session.execute(
        select(Paper.id, paper_text(Paper.title, Paper.abstract))
        .where(Paper.embedding.is_(None))
        .order_by(Paper.fetched_at.desc(), Paper.id.desc())
        .limit(batch_limit)
    ).all()
    for start in range(0, len(papers), COMMIT_EVERY):
        _store(session, Paper, papers[start : start + COMMIT_EVERY], embed)
        # A drawer created meanwhile waits for one chunk, not for the whole batch.
        _embed_drawers(session, embed)
    return len(papers)
