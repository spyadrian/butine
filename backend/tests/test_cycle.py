import uuid
from datetime import timedelta

from sqlalchemy import func, select

from app.models import Drawer, Match, Paper, User
from app.services import cycle as cycle_module
from app.services import embeddings
from app.services.cycle import run_cycle
from tests.test_embeddings import FakeEmbedder
from tests.test_fetcher import FakeArxiv, add_source, ago, arxiv_with
from tests.test_purge import add_paper


def counts(cycle):
    return {
        "feeds_polled": cycle.feeds_polled,
        "new_papers": cycle.new_papers,
        "errors": cycle.errors,
        "purged": cycle.purged,
        "embedded_papers": cycle.embedded_papers,
        "pending_embeddings": cycle.pending_embeddings,
    }


def test_a_cycle_fetches_purges_embeds_and_is_recorded(session):
    add_source(session, "cs")
    add_paper(session, "old", timedelta(days=31))  # its source "src-old" has nothing new

    arxiv = arxiv_with("2410.1", "2410.2")
    cycle = run_cycle(session, arxiv.client(), FakeEmbedder())

    assert cycle.id is not None
    assert counts(cycle) == {
        "feeds_polled": 2,
        "new_papers": 2,
        "errors": 0,
        "purged": 1,
        "embedded_papers": 2,
        "pending_embeddings": 0,
    }


def test_an_embedding_failure_keeps_what_was_done_and_counts_one_error(session, monkeypatch):
    monkeypatch.setattr(embeddings, "COMMIT_EVERY", 1)
    first_chunk = FakeEmbedder()

    def breaks_on_second_chunk(texts):
        if first_chunk.calls:
            raise RuntimeError("model crashed")
        return first_chunk(texts)

    add_source(session, "cs")
    add_paper(session, "old", timedelta(days=31))
    arxiv = arxiv_with("2410.1", "2410.2", "2410.3")
    cycle = run_cycle(session, arxiv.client(), breaks_on_second_chunk)

    assert cycle.id is not None
    assert (cycle.new_papers, cycle.errors, cycle.purged) == (3, 1, 1)
    assert (cycle.embedded_papers, cycle.pending_embeddings) == (1, 2)


def test_an_embedding_failure_before_any_commit_keeps_the_purge(session):
    def broken(texts):
        raise RuntimeError("model crashed")

    add_source(session, "cs")
    add_paper(session, "old", timedelta(days=31))
    arxiv = arxiv_with("2410.1")
    cycle = run_cycle(session, arxiv.client(), broken)

    assert (cycle.purged, cycle.errors, cycle.embedded_papers) == (1, 1, 0)
    assert session.scalar(select(func.count()).select_from(Paper)) == 1  # only 2410.1


def test_papers_over_the_batch_limit_stay_pending(session, monkeypatch):
    monkeypatch.setattr(cycle_module, "EMBED_BATCH_LIMIT", 2)
    add_source(session, "cs")
    arxiv = arxiv_with("2410.1", "2410.2", "2410.3")

    cycle = run_cycle(session, arxiv.client(), FakeEmbedder())

    assert (cycle.embedded_papers, cycle.pending_embeddings) == (2, 1)


class FakeLLM:
    """Write "Headline: <title>" for each paper and remember the titles it was given."""

    def __init__(self, headline=lambda title: f"Headline: {title}"):
        self.headline = headline
        self.titles: list[str] = []

    def write_headline(self, title: str, abstract: str) -> str | None:
        self.titles.append(title)
        return self.headline(title)


def add_drawer(session) -> None:
    """A drawer the cycle embeds like every paper, so it matches each one (FakeEmbedder)."""
    user = User(id=uuid.uuid4())
    session.add(user)
    session.flush()
    session.add(Drawer(user_id=user.id, name="d", icon="label", prompt="p"))
    session.flush()


def add_unmatched_paper(session, title: str) -> None:
    """An embedded paper orthogonal to every FakeEmbedder vector: no drawer keeps it."""
    source = add_source(session, f"src-{title}")
    session.add(
        Paper(
            external_id=title,
            source_id=source.id,
            title=title,
            authors=[],
            abstract="A",
            categories=[],
            link="https://example.org",
            embedding=[0.0, 0.0, 1.0] + [0.0] * 381,
        )
    )
    session.flush()


def headlines(session) -> dict[str, str | None]:
    return dict(session.execute(select(Paper.title, Paper.headline)).all())


def test_a_paper_with_a_match_gets_a_headline_and_one_without_is_never_sent(session):
    add_source(session, "cs")
    add_drawer(session)
    add_unmatched_paper(session, "Unmatched")
    arxiv = FakeArxiv()
    arxiv.add("cs", "2410.1", ago(hours=1), title="Matched")
    llm = FakeLLM()

    cycle = run_cycle(session, arxiv.client(), FakeEmbedder(), llm)

    assert llm.titles == ["Matched"]
    assert headlines(session) == {"Matched": "Headline: Matched", "Unmatched": None}
    assert (cycle.headlines_written, cycle.pending_headlines) == (1, 0)


def test_headlines_are_capped_per_pass_newest_papers_first(session, monkeypatch):
    monkeypatch.setattr(cycle_module, "HEADLINE_BATCH_LIMIT", 2)
    add_source(session, "cs")
    add_drawer(session)
    arxiv = FakeArxiv()
    for hours, title in ((3, "Oldest"), (1, "Newest"), (2, "Middle")):
        arxiv.add("cs", f"2410.{hours}", ago(hours=hours), title=title)
    llm = FakeLLM()

    cycle = run_cycle(session, arxiv.client(), FakeEmbedder(), llm)

    assert llm.titles == ["Newest", "Middle"]
    assert (cycle.headlines_written, cycle.pending_headlines) == (2, 1)
    run_cycle(session, FakeArxiv().client(), FakeEmbedder(), llm)
    assert llm.titles[2:] == ["Oldest"]


def test_matches_recorded_before_headlines_existed_get_theirs(session):
    add_source(session, "cs")
    add_drawer(session)
    run_cycle(session, arxiv_with("2410.1").client(), FakeEmbedder())  # no LLM yet
    llm = FakeLLM()

    cycle = run_cycle(session, FakeArxiv().client(), FakeEmbedder(), llm)

    assert len(llm.titles) == 1
    assert (cycle.headlines_written, cycle.pending_headlines) == (1, 0)


def test_without_an_llm_the_headlines_wait_without_error(session):
    add_source(session, "cs")
    add_drawer(session)

    cycle = run_cycle(session, arxiv_with("2410.1", "2410.2").client(), FakeEmbedder(), None)

    assert (cycle.errors, cycle.headlines_written, cycle.pending_headlines) == (0, 0, 2)


def test_an_answer_off_format_is_dropped_and_retried_next_pass(session):
    add_source(session, "cs")
    add_drawer(session)
    arxiv = FakeArxiv()
    arxiv.add("cs", "2410.1", ago(hours=1), title="Good")
    arxiv.add("cs", "2410.2", ago(hours=2), title="Bad")
    rejected = FakeLLM(lambda title: None if title == "Bad" else f"Headline: {title}")

    cycle = run_cycle(session, arxiv.client(), FakeEmbedder(), rejected)

    assert headlines(session) == {"Good": "Headline: Good", "Bad": None}
    assert (cycle.errors, cycle.headlines_written, cycle.pending_headlines) == (0, 1, 1)
    run_cycle(session, FakeArxiv().client(), FakeEmbedder(), FakeLLM())
    assert headlines(session)["Bad"] == "Headline: Bad"


def test_an_llm_failure_counts_one_error_and_keeps_the_rest(session):
    def down_after_one(title):
        if title == "Second":
            raise RuntimeError("API down")
        return f"Headline: {title}"

    add_source(session, "cs")
    add_drawer(session)
    arxiv = FakeArxiv()
    for hours, title in ((1, "First"), (2, "Second"), (3, "Third")):
        arxiv.add("cs", f"2410.{hours}", ago(hours=hours), title=title)

    cycle = run_cycle(session, arxiv.client(), FakeEmbedder(), FakeLLM(down_after_one))

    assert (cycle.new_papers, cycle.embedded_papers, cycle.errors) == (3, 3, 1)
    assert session.scalar(select(func.count()).select_from(Match)) == 3
    assert headlines(session) == {"First": "Headline: First", "Second": None, "Third": None}
    assert (cycle.headlines_written, cycle.pending_headlines) == (1, 2)
