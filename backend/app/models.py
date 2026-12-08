import uuid
from datetime import datetime
from enum import StrEnum

from pgvector.sqlalchemy import Vector
from sqlalchemy import (
    CheckConstraint,
    DateTime,
    ForeignKey,
    SmallInteger,
    String,
    Text,
    func,
    text,
)
from sqlalchemy.dialects.postgresql import ARRAY, JSONB
from sqlalchemy.orm import DeclarativeBase, Mapped, mapped_column

EMBEDDING_DIM = 384  # granite-embedding-small-english-r2, see docs/adr/0005

DRAWER_LIMITS = {"free": 2, "paid": 10}  # the plans, and how many drawers each allows


class Base(DeclarativeBase):
    pass


class Source(Base):
    """An arXiv archive from the fixed catalog (sources.yaml), read once for all users."""

    __tablename__ = "sources"

    id: Mapped[int] = mapped_column(primary_key=True)
    slug: Mapped[str] = mapped_column(String(100), unique=True)
    name: Mapped[str] = mapped_column(String(200))
    query: Mapped[str] = mapped_column(String(200))  # arXiv API search_query, "cat:cs.*"
    kind: Mapped[str] = mapped_column(String(20))
    active: Mapped[bool] = mapped_column(default=True)
    # Fetch state, filled by the worker.
    # Watermark: the latest first submission read, moved only by a read that went through.
    last_submitted_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    next_fetch_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )
    consecutive_failures: Mapped[int] = mapped_column(default=0)
    last_error: Mapped[str | None]


class Paper(Base):
    """A paper, stored once even when several sources list it."""

    __tablename__ = "papers"

    id: Mapped[int] = mapped_column(primary_key=True)
    external_id: Mapped[str] = mapped_column(String(200), unique=True)
    source_id: Mapped[int] = mapped_column(ForeignKey("sources.id"))  # first source seen
    title: Mapped[str] = mapped_column(Text)
    authors: Mapped[list[str]] = mapped_column(ARRAY(Text))
    abstract: Mapped[str] = mapped_column(Text)
    categories: Mapped[list[str]] = mapped_column(ARRAY(Text))
    # "cs.AR"; received by RSS: its first category, or empty (ADR 0015).
    primary_category: Mapped[str] = mapped_column(String(50), server_default="")
    comment: Mapped[str | None] = mapped_column(Text)  # the authors', "12 pages, 4 figures"
    affiliation: Mapped[str | None] = mapped_column(Text)  # first author's; a top pick's text wins
    link: Mapped[str] = mapped_column(String(2000))
    published_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    # When Butine first received it, never reset (New, purge, date fallback).
    fetched_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    embedding = mapped_column(Vector(EMBEDDING_DIM))  # NULL until the worker embeds it
    # One sentence written by the LLM once the paper has a match, shared by every user.
    headline: Mapped[str | None] = mapped_column(Text)
    # Answers off format the LLM gave for its headline: at paper_queue.OFF_FORMAT_LIMIT, the
    # paper leaves the queue.
    headline_rejections: Mapped[int] = mapped_column(SmallInteger, server_default="0")
    # What reading a top pick in full left (ADR 0016); its text is never stored.
    # When it was read: once, even without an HTML version.
    top_pick_read_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    # [{"value": "93.4%", "label": "top-1 accuracy"}], at most two; [] without a telling number.
    key_figures: Mapped[list[dict] | None] = mapped_column(JSONB)
    has_code: Mapped[bool | None]  # a link to its code: yes, no, or unknown (None)
    # The same for reading it as a top pick.
    top_pick_rejections: Mapped[int] = mapped_column(SmallInteger, server_default="0")


# A paper as the API shows it, and the order every list of papers uses.
PAPER_COLUMNS = (
    Paper.external_id,
    Paper.title,
    Paper.authors,
    Paper.abstract,
    Paper.categories,
    Paper.primary_category,
    Paper.affiliation,
    Paper.link,
    Paper.published_at,
    Paper.fetched_at,
    Source.name.label("source"),
)
# id breaks ties so pages never overlap or skip papers.
NEWEST_FIRST = (Paper.published_at.desc().nulls_last(), Paper.id.desc())


class FetchCycle(Base):
    """One worker cycle, kept for /v1/stats and monitoring."""

    __tablename__ = "fetch_cycles"

    id: Mapped[int] = mapped_column(primary_key=True)
    started_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    duration_ms: Mapped[int]
    feeds_polled: Mapped[int]
    new_papers: Mapped[int]
    errors: Mapped[int]
    purged: Mapped[int]
    embedded_papers: Mapped[int]
    pending_embeddings: Mapped[int]  # papers still without embedding at the end of the cycle
    headlines_written: Mapped[int]
    pending_headlines: Mapped[int]  # papers still waiting for a headline at the end
    top_picks_read: Mapped[int]  # in full, or from the abstract alone (ADR 0016)


class User(Base):
    """An anonymous account: the UUID is its only credential until real auth exists."""

    __tablename__ = "users"
    __table_args__ = (CheckConstraint(f"plan IN {tuple(DRAWER_LIMITS)}", name="users_plan_check"),)

    id: Mapped[uuid.UUID] = mapped_column(
        primary_key=True, server_default=text("gen_random_uuid()")
    )
    plan: Mapped[str] = mapped_column(String(10), server_default="free")
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


class Drawer(Base):
    """A topic a user follows: a name, an icon and a prompt, in English."""

    __tablename__ = "drawers"

    id: Mapped[int] = mapped_column(primary_key=True)
    user_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"))
    name: Mapped[str] = mapped_column(String(24))
    icon: Mapped[str] = mapped_column(String(40))  # id from the app's closed icon set
    prompt: Mapped[str] = mapped_column(String(500))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    embedding = mapped_column(Vector(EMBEDDING_DIM))  # NULL until the worker embeds it


class Match(Base):
    """A paper kept by a drawer, recorded by the worker when it embeds either of them."""

    __tablename__ = "matches"

    drawer_id: Mapped[int] = mapped_column(
        ForeignKey("drawers.id", ondelete="CASCADE"), primary_key=True
    )
    paper_id: Mapped[int] = mapped_column(
        ForeignKey("papers.id", ondelete="CASCADE"), primary_key=True, index=True
    )
    score: Mapped[float]  # similarity of the paper with the drawer's prompt


class DrawerStatus(StrEnum):
    """Frozen past the plan's limit, else pending until the worker embeds the prompt, else ready."""

    PENDING = "pending"
    READY = "ready"
    FROZEN = "frozen"
