from datetime import timedelta

from sqlalchemy import func, select

from app.models import Paper
from app.services import cycle as cycle_module
from app.services import embeddings
from app.services.cycle import run_cycle
from tests.test_embeddings import FakeEmbedder
from tests.test_fetcher import add_source, arxiv_feed, serve
from tests.test_purge import add_paper


def counts(cycle):
    return {
        "feeds_polled": cycle.feeds_polled,
        "new_papers": cycle.new_papers,
        "updated_papers": cycle.updated_papers,
        "errors": cycle.errors,
        "purged": cycle.purged,
        "embedded_papers": cycle.embedded_papers,
        "pending_embeddings": cycle.pending_embeddings,
    }


def test_a_cycle_fetches_purges_embeds_and_is_recorded(session):
    add_source(session, "cs")
    add_paper(session, "old", timedelta(days=31))  # its source "src-old" answers 304

    feed = arxiv_feed(("2410.1", 1, "A"), ("2410.2", 1, "B"))
    cycle = run_cycle(session, serve({"cs": feed, "src-old": b""}), FakeEmbedder())

    assert cycle.id is not None
    assert counts(cycle) == {
        "feeds_polled": 2,
        "new_papers": 2,
        "updated_papers": 0,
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
    feed = arxiv_feed(("2410.1", 1, "A"), ("2410.2", 1, "B"), ("2410.3", 1, "C"))
    cycle = run_cycle(session, serve({"cs": feed, "src-old": b""}), breaks_on_second_chunk)

    assert cycle.id is not None
    assert (cycle.new_papers, cycle.errors, cycle.purged) == (3, 1, 1)
    assert (cycle.embedded_papers, cycle.pending_embeddings) == (1, 2)


def test_an_embedding_failure_before_any_commit_keeps_the_purge(session):
    def broken(texts):
        raise RuntimeError("model crashed")

    add_source(session, "cs")
    add_paper(session, "old", timedelta(days=31))
    feed = arxiv_feed(("2410.1", 1, "A"))
    cycle = run_cycle(session, serve({"cs": feed, "src-old": b""}), broken)

    assert (cycle.purged, cycle.errors, cycle.embedded_papers) == (1, 1, 0)
    assert session.scalar(select(func.count()).select_from(Paper)) == 1  # only 2410.1


def test_papers_over_the_batch_limit_stay_pending(session, monkeypatch):
    monkeypatch.setattr(cycle_module, "EMBED_BATCH_LIMIT", 2)
    add_source(session, "cs")
    feed = arxiv_feed(("2410.1", 1, "A"), ("2410.2", 1, "B"), ("2410.3", 1, "C"))

    cycle = run_cycle(session, serve({"cs": feed}), FakeEmbedder())

    assert (cycle.embedded_papers, cycle.pending_embeddings) == (2, 1)
