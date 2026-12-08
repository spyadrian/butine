import math
import uuid
from datetime import UTC, datetime, timedelta

import pytest
from sqlalchemy import delete, func, select

from app.models import Drawer, Match, Paper, Source, User
from app.services import match
from app.services.match import (
    matches,
    record_drawer_matches,
    record_paper_matches,
    rematch,
)

CREATED = datetime(2026, 10, 20, tzinfo=UTC)
LATER = datetime(2026, 10, 25, tzinfo=UTC)


@pytest.fixture
def user(session):
    user = User(id=uuid.uuid4())
    session.add(user)
    session.flush()
    return user


@pytest.fixture
def source(session):
    source = Source(slug="cs", name="CS", query="cat:cs.*", kind="arxiv")
    session.add(source)
    session.flush()
    return source


def at(degrees):
    """Unit vector at `degrees` from the drawer vector [1, 0, …]: its similarity is cos(degrees)."""
    return [math.cos(math.radians(degrees)), math.sin(math.radians(degrees))] + [0.0] * 382


def vector(similarity):
    """Unit vector whose similarity with the drawer vector [1, 0, …] is `similarity`."""
    return [similarity, math.sqrt(1 - similarity**2)] + [0.0] * 382


DRAWER_VECTOR = at(0)


def add_drawer(session, user, embedding=DRAWER_VECTOR, created_at=CREATED):
    drawer = Drawer(
        user_id=user.id, name="d", icon="l", prompt="p", created_at=created_at, embedding=embedding
    )
    session.add(drawer)
    session.flush()
    record_drawer_matches(session, [drawer.id])  # as the worker does once it embeds it
    return drawer


def add_paper(session, source, number, embedding=None, day=25, published=True):
    date = datetime(2026, 10, day, tzinfo=UTC)
    paper = Paper(
        external_id=f"arxiv:2410.{number:05d}",
        source_id=source.id,
        title=f"Paper {number}",
        authors=["Ada Lovelace"],
        abstract="Abstract.",
        categories=["cs.AI"],
        link=f"https://arxiv.org/abs/2410.{number:05d}",
        published_at=date if published else None,
        fetched_at=date,
        embedding=embedding or vector(0.9),
    )
    session.add(paper)
    session.flush()
    record_paper_matches(session, [paper.id])  # as the worker does once it embeds it
    return paper


def titles(rows):
    return [row["title"] for row in rows]


def test_threshold_keeps_papers_just_above(session, user, source):
    drawer = add_drawer(session, user)
    add_paper(session, source, 1, vector(0.82))
    add_paper(session, source, 2, vector(0.80))

    (paper,) = matches(session, user, drawer.id)

    assert paper["title"] == "Paper 1"
    assert paper["source"] == "CS"
    assert paper["score"] == pytest.approx(0.82, abs=1e-4)
    assert paper["drawer_ids"] == [drawer.id]


def test_backfill_keeps_papers_of_the_last_seven_days(session, user, source):
    drawer = add_drawer(session, user)
    add_paper(session, source, 1, day=14)  # 6 days before the drawer
    add_paper(session, source, 2, day=12)  # 8 days before
    add_paper(session, source, 3, day=14, published=False)  # falls back on fetched_at

    assert titles(matches(session, user, drawer.id)) == ["Paper 1", "Paper 3"]


def test_backfill_follows_each_drawers_date(session, user, source):
    old = add_drawer(session, user)  # created on the 20th: keeps papers from the 13th
    add_drawer(session, user, at(20), created_at=LATER)  # created on the 25th: from the 18th
    add_paper(session, source, 1, day=15)

    (paper,) = matches(session, user)
    assert paper["drawer_ids"] == [old.id]


def test_newest_first_and_pages_never_overlap(session, user, source):
    drawer = add_drawer(session, user)
    add_paper(session, source, 1, day=21)
    add_paper(session, source, 2, day=23)
    add_paper(session, source, 3, day=22)
    add_paper(session, source, 4, published=False)

    newest_first = ["Paper 2", "Paper 3", "Paper 1", "Paper 4"]
    assert titles(matches(session, user, drawer.id)) == newest_first
    assert titles(matches(session, user, drawer.id, limit=2, offset=1)) == ["Paper 3", "Paper 1"]


def test_pending_drawer_has_no_matches(session, user, source):
    drawer = add_drawer(session, user, embedding=None)
    add_paper(session, source, 1)

    assert matches(session, user, drawer.id) == []
    assert matches(session, user) == []


def test_unknown_or_other_users_drawer_is_none(session, user, source):
    other = User(id=uuid.uuid4())
    session.add(other)
    session.flush()
    drawer = add_drawer(session, other)
    add_paper(session, source, 1)

    assert matches(session, user, drawer.id) is None
    assert matches(session, user, 999999) is None
    assert matches(session, user) == []


def test_all_merges_drawers_with_best_score(session, user, source):
    first = add_drawer(session, user)
    second = add_drawer(session, user, at(40))
    add_paper(session, source, 1, at(-10), day=25)  # first: cos 10°, second: cos 50° ≈ 0.64
    add_paper(session, source, 2, at(15), day=26)  # first: cos 15°, second: cos 25° ≈ 0.91

    both, only_first = matches(session, user)

    assert both["title"] == "Paper 2"
    assert both["drawer_ids"] == [first.id, second.id]
    assert both["score"] == pytest.approx(math.cos(math.radians(15)), abs=1e-4)
    assert only_first["drawer_ids"] == [first.id]
    assert only_first["score"] == pytest.approx(math.cos(math.radians(10)), abs=1e-4)


def test_one_drawer_keeps_its_own_score(session, user, source):
    add_drawer(session, user)
    second = add_drawer(session, user, at(40))
    add_paper(session, source, 1, at(15))  # first: cos 15°, second: cos 25°

    (paper,) = matches(session, user, second.id)

    assert paper["drawer_ids"] == [second.id]
    assert paper["score"] == pytest.approx(math.cos(math.radians(25)), abs=1e-4)


def test_frozen_drawer_has_no_matches(session, user, source):
    first, second, frozen = (add_drawer(session, user) for _ in range(3))  # Free: 2 active
    add_paper(session, source, 1)

    assert matches(session, user, frozen.id) == []
    assert matches(session, user)[0]["drawer_ids"] == [first.id, second.id]


def recorded(session) -> int:
    return session.scalar(select(func.count()).select_from(Match))


def test_a_drawer_gets_the_papers_already_there(session, user, source):
    add_paper(session, source, 1)
    drawer = add_drawer(session, user)

    assert matches(session, user, drawer.id)[0]["title"] == "Paper 1"


def test_only_papers_above_the_threshold_are_recorded(session, user, source):
    add_drawer(session, user)
    add_paper(session, source, 1, vector(0.85))
    add_paper(session, source, 2, vector(0.5))

    assert recorded(session) == 1


def test_deleting_a_drawer_or_a_paper_takes_its_matches(session, user, source):
    drawer = add_drawer(session, user)
    paper = add_paper(session, source, 1)
    add_paper(session, source, 2)
    assert recorded(session) == 2

    session.execute(delete(Paper).where(Paper.id == paper.id))
    assert recorded(session) == 1
    session.execute(delete(Drawer).where(Drawer.id == drawer.id))
    assert recorded(session) == 0


def test_a_raised_threshold_applies_at_once(session, user, source, monkeypatch):
    drawer = add_drawer(session, user)
    add_paper(session, source, 1, vector(0.85))
    add_paper(session, source, 2, vector(0.9))

    monkeypatch.setattr(match, "MATCH_THRESHOLD", 0.88)
    assert titles(matches(session, user, drawer.id)) == ["Paper 2"]


def test_rematch_follows_a_lowered_threshold(session, user, source, monkeypatch):
    drawer = add_drawer(session, user)
    add_paper(session, source, 1, vector(0.85))
    add_paper(session, source, 2, vector(0.8))

    monkeypatch.setattr(match, "MATCH_THRESHOLD", 0.79)
    assert rematch(session) == 2
    assert titles(matches(session, user, drawer.id)) == ["Paper 2", "Paper 1"]


def test_a_match_at_the_top_pick_threshold_is_a_top_pick(session, user, source):
    drawer = add_drawer(session, user)
    add_paper(session, source, 1, vector(0.87), day=25)
    add_paper(session, source, 2, vector(0.84), day=24)

    top, other = matches(session, user, drawer.id)

    assert (top["title"], top["top_pick"]) == ("Paper 1", True)
    assert (other["title"], other["top_pick"]) == ("Paper 2", False)


def top_picks(rows):
    return {row["title"]: row["top_pick"] for row in rows}


def test_all_counts_a_top_pick_of_any_drawer_one_drawer_only_its_own(session, user, source):
    first = add_drawer(session, user)
    second = add_drawer(session, user, at(40))
    add_paper(session, source, 1, at(5))  # first: cos 5° ≈ 0.996, second: cos 35° ≈ 0.819

    assert top_picks(matches(session, user)) == {"Paper 1": True}
    assert top_picks(matches(session, user, first.id)) == {"Paper 1": True}
    assert top_picks(matches(session, user, second.id)) == {"Paper 1": False}


def test_a_frozen_drawer_makes_no_top_pick(session, user, source):
    add_drawer(session, user, at(35))
    add_drawer(session, user, at(35))
    add_drawer(session, user)  # frozen on Free, the only one close enough for a top pick
    add_paper(session, source, 1, at(0))  # active drawers: cos 35° ≈ 0.819

    assert top_picks(matches(session, user)) == {"Paper 1": False}


def test_a_changed_top_pick_threshold_applies_at_once(session, user, source, monkeypatch):
    drawer = add_drawer(session, user)
    add_paper(session, source, 1, vector(0.87))
    add_paper(session, source, 2, vector(0.84))

    monkeypatch.setattr(match, "TOP_PICK_THRESHOLD", 0.9)
    assert top_picks(matches(session, user, drawer.id)) == {"Paper 1": False, "Paper 2": False}
    monkeypatch.setattr(match, "TOP_PICK_THRESHOLD", 0.83)
    assert top_picks(matches(session, user, drawer.id)) == {"Paper 1": True, "Paper 2": True}


NOW = datetime(2026, 10, 26, 12, tzinfo=UTC)


def add_paper_at(session, source, number, similarity, published_at):
    paper = add_paper(session, source, number, vector(similarity))
    paper.published_at = published_at
    session.flush()
    return paper


def leads(rows):
    return [(row["title"], row["lead"]) for row in rows]


def test_todays_top_picks_lead_the_feed_newest_first(session, user, source):
    drawer = add_drawer(session, user)
    add_paper_at(session, source, 1, 0.84, NOW - timedelta(hours=1))
    add_paper_at(session, source, 2, 0.9, NOW - timedelta(hours=20))
    add_paper_at(session, source, 3, 0.9, NOW - timedelta(hours=10))
    add_paper_at(session, source, 4, 0.9, NOW - timedelta(hours=25))  # a top pick, too old
    add_paper_at(session, source, 5, 0.84, NOW - timedelta(hours=30))

    expected = [
        ("Paper 3", True),
        ("Paper 2", True),
        ("Paper 1", False),
        ("Paper 4", False),
        ("Paper 5", False),
    ]
    assert leads(matches(session, user, drawer.id, as_of=NOW)) == expected
    assert leads(matches(session, user, as_of=NOW)) == expected
    assert matches(session, user, as_of=NOW)[3]["top_pick"] is True


def test_a_top_pick_of_exactly_24_hours_no_longer_leads(session, user, source):
    drawer = add_drawer(session, user)
    add_paper_at(session, source, 1, 0.9, NOW - timedelta(hours=24))
    add_paper_at(session, source, 2, 0.84, NOW - timedelta(hours=2))

    assert leads(matches(session, user, drawer.id, as_of=NOW)) == [
        ("Paper 2", False),
        ("Paper 1", False),
    ]


def test_pages_of_one_read_neither_repeat_nor_skip_as_a_top_pick_ages(session, user, source):
    drawer = add_drawer(session, user)
    add_paper_at(session, source, 1, 0.9, NOW - timedelta(hours=23))  # leads until NOW + 1h
    for number in range(2, 6):
        add_paper_at(session, source, number, 0.84, NOW - timedelta(hours=number))

    first = matches(session, user, drawer.id, limit=2, as_of=NOW)
    # Two hours later the top pick has left the lead, but the read keeps its `as_of`.
    rest = matches(session, user, drawer.id, limit=10, offset=2, as_of=NOW)

    assert titles(first + rest) == ["Paper 1", "Paper 2", "Paper 3", "Paper 4", "Paper 5"]
    later = matches(session, user, drawer.id, as_of=NOW + timedelta(hours=2))
    assert titles(later) == ["Paper 2", "Paper 3", "Paper 4", "Paper 5", "Paper 1"]
