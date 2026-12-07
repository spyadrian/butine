"""Match: which papers a user's drawers keep, and how a text becomes a vector to compare."""

import uuid
from datetime import timedelta

import numpy as np
from sqlalchemy import exists, func, select
from sqlalchemy.dialects.postgresql import aggregate_order_by
from sqlalchemy.orm import Session

from app.config import BACKFILL_DAYS, MATCH_THRESHOLD
from app.models import NEWEST_FIRST, PAPER_COLUMNS, Drawer, Paper, Source


def paper_text(title, abstract):
    """The text embedded for a paper; works on strings and on SQL columns."""
    return title + "\n\n" + abstract


def normalize(vector):
    """Unit vector, so that cosine similarity is a dot product."""
    vector = np.asarray(vector, dtype=np.float32)
    return vector / np.linalg.norm(vector, axis=-1, keepdims=True)


def similarity(embedding):
    """SQL score of each paper against a drawer's embedding (a column, or a normalized vector)."""
    # Vectors are normalized, so 1 - cosine distance is the similarity.
    return 1 - Paper.embedding.cosine_distance(embedding)


def matches(session: Session, user_id: uuid.UUID, drawer_id: int | None = None, limit=50, offset=0):
    """The Feed: the matches of all the user's drawers (All), or of one drawer, newest first.

    Each row has the paper columns, `score` (the best among the drawers) and `drawer_ids`.
    None when `drawer_id` is not one of the user's drawers.
    """
    drawers = Drawer.user_id == user_id
    if drawer_id is not None:
        drawers &= Drawer.id == drawer_id
        if not session.scalar(select(exists().where(drawers))):
            return None
    # Pending drawers have no embedding: their score is NULL and never matches.
    score = similarity(Drawer.embedding)
    published = func.coalesce(Paper.published_at, Paper.fetched_at)
    since = Drawer.created_at - timedelta(days=BACKFILL_DAYS)
    query = (
        select(
            *PAPER_COLUMNS,
            func.max(score).label("score"),
            func.array_agg(aggregate_order_by(Drawer.id, Drawer.id)).label("drawer_ids"),
        )
        .join(Source)
        .join(Drawer, drawers)
        .where(score >= MATCH_THRESHOLD, published >= since)
        .group_by(Paper.id, Source.id)
        .order_by(*NEWEST_FIRST)
        .limit(limit)
        .offset(offset)
    )
    return session.execute(query).mappings().all()
