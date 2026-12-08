"""Match: which papers a user's drawers keep, and how a text becomes a vector to compare.

The worker records the matches when it embeds a paper or a drawer; the Feed only reads them.
"""

from datetime import timedelta

import numpy as np
from sqlalchemy import ColumnElement, delete, exists, func, select, true
from sqlalchemy.dialects.postgresql import aggregate_order_by, insert
from sqlalchemy.orm import Session

from app.config import BACKFILL_DAYS, MATCH_THRESHOLD, TOP_PICK_THRESHOLD
from app.models import NEWEST_FIRST, PAPER_COLUMNS, Drawer, Match, Paper, Source, User
from app.services.plan import active_drawers


def paper_text(title, abstract):
    """The text embedded for a paper, built in SQL from its columns."""
    return title + "\n\n" + abstract


def normalize(vector):
    """Unit vector, so that cosine similarity is a dot product."""
    vector = np.asarray(vector, dtype=np.float32)
    return vector / np.linalg.norm(vector)


def similarity(embedding):
    """SQL score of each paper against a drawer's embedding (a column, or a normalized vector)."""
    # Vectors are normalized, so 1 - cosine distance is the similarity.
    return 1 - Paper.embedding.cosine_distance(embedding)


def _record(session: Session, among: ColumnElement[bool]) -> None:
    """Record the matches between embedded papers and drawers, among those `among` selects."""
    score = similarity(Drawer.embedding)
    found = (
        select(Drawer.id, Paper.id, score)
        .select_from(Paper)
        .join(Drawer, true())
        .where(among, Paper.embedding.is_not(None), Drawer.embedding.is_not(None))
        .where(score >= MATCH_THRESHOLD)
    )
    stmt = insert(Match).from_select(["drawer_id", "paper_id", "score"], found)
    session.execute(
        stmt.on_conflict_do_update(
            index_elements=[Match.drawer_id, Match.paper_id], set_={"score": stmt.excluded.score}
        )
    )


def record_paper_matches(session: Session, paper_ids: list[int]) -> None:
    """Record the matches of papers just embedded, against every embedded drawer."""
    _record(session, Paper.id.in_(paper_ids))


def record_drawer_matches(session: Session, drawer_ids: list[int]) -> None:
    """Record the matches of drawers just embedded, against every embedded paper."""
    _record(session, Drawer.id.in_(drawer_ids))


def rematch(session: Session) -> int:
    """Record every match again, e.g. after MATCH_THRESHOLD changed; return how many."""
    session.execute(delete(Match))
    _record(session, true())
    return session.scalar(select(func.count()).select_from(Match))


def matches(session: Session, user: User, drawer_id: int | None = None, limit=50, offset=0):
    """The Feed: the matches of the user's active drawers (All), or of one drawer, newest first.

    Each row has the paper columns, its `headline` (None until written), `score` (the best
    among the drawers), `drawer_ids` and `top_pick`: whether that best score reaches
    TOP_PICK_THRESHOLD, so in All a top pick of any active drawer, and in one drawer a top
    pick of that drawer.
    None when `drawer_id` is not one of the user's drawers; [] when it is frozen.
    """
    drawers = Drawer.user_id == user.id
    if drawer_id is not None:
        drawers &= Drawer.id == drawer_id
        if not session.scalar(select(exists().where(drawers))):
            return None
    drawers &= Drawer.id.in_(active_drawers(user))
    published = func.coalesce(Paper.published_at, Paper.fetched_at)
    since = Drawer.created_at - timedelta(days=BACKFILL_DAYS)
    query = (
        select(
            *PAPER_COLUMNS,
            Paper.headline,
            func.max(Match.score).label("score"),
            func.array_agg(aggregate_order_by(Drawer.id, Drawer.id)).label("drawer_ids"),
            # Read here, not recorded: a changed threshold applies at once.
            (func.max(Match.score) >= TOP_PICK_THRESHOLD).label("top_pick"),
        )
        .select_from(Match)
        .join(Drawer, (Drawer.id == Match.drawer_id) & drawers)
        .join(Paper, Paper.id == Match.paper_id)
        .join(Source, Source.id == Paper.source_id)
        # A threshold raised since the matches were recorded applies at once.
        .where(Match.score >= MATCH_THRESHOLD, published >= since)
        .group_by(Paper.id, Source.id)
        .order_by(*NEWEST_FIRST)
        .limit(limit)
        .offset(offset)
    )
    return session.execute(query).mappings().all()
