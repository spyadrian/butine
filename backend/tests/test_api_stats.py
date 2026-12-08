import json
from datetime import datetime, timedelta

from app.worker import run_once
from tests.test_cycle import FakeLLM, add_drawer
from tests.test_embeddings import FakeEmbedder
from tests.test_fetcher import add_source, arxiv_with
from tests.test_purge import add_paper


def test_stats_without_any_cycle(client):
    assert client.get("/v1/stats").json() == {
        "last_cycle": None,
        "active_sources": 0,
        "inactive_sources": 0,
        "papers": 0,
    }


def test_stats_match_last_cycle_log(client, session, capsys):
    add_source(session, "cs")
    add_source(session, "off", active=False)
    add_paper(session, "old", timedelta(days=31))  # its source "src-old" has nothing new
    add_drawer(session)

    arxiv = arxiv_with("2410.1", "2410.2")
    run_once(session, arxiv.client(), FakeEmbedder(), FakeLLM())

    log = json.loads(capsys.readouterr().out)
    stats = client.get("/v1/stats").json()
    cycle = stats["last_cycle"]
    # Same instant, but Pydantic writes "Z" where isoformat() writes "+00:00".
    assert datetime.fromisoformat(cycle.pop("started_at")) == datetime.fromisoformat(
        log.pop("started_at")
    )
    assert cycle == log
    assert (log["feeds_polled"], log["new_papers"], log["errors"], log["purged"]) == (2, 2, 0, 1)
    assert (log["embedded_papers"], log["pending_embeddings"]) == (2, 0)
    assert (log["headlines_written"], log["pending_headlines"]) == (2, 0)
    assert log["top_picks_read"] == 2  # without HTML versions, read all the same
    assert log.keys() == {
        "duration_ms",
        "feeds_polled",
        "new_papers",
        "errors",
        "purged",
        "embedded_papers",
        "pending_embeddings",
        "headlines_written",
        "pending_headlines",
        "top_picks_read",
    }  # no count of updated papers: a known paper is never rewritten
    assert (stats["active_sources"], stats["inactive_sources"], stats["papers"]) == (2, 1, 2)
