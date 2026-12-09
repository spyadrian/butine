"""HTTP side of the Feed; the matching rules are tested in test_match.py."""

import math
from datetime import UTC, datetime

import pytest

from app.models import Drawer, Paper, Source
from app.services.match import rematch

DRAWER_VECTOR = [1.0] + [0.0] * 383
PAPER_VECTOR = [0.9, math.sqrt(1 - 0.9**2)] + [0.0] * 382  # similarity 0.9


@pytest.fixture
def headers(client):
    return {"X-User-Id": client.post("/v1/users").json()["id"]}


@pytest.fixture
def drawer(session, headers):
    session.add(Source(slug="cs", name="CS", query="cat:cs.*", kind="arxiv"))
    session.flush()
    session.add(
        Paper(
            external_id="arxiv:2410.00001",
            source_id=session.query(Source).one().id,
            title="Paper 1",
            authors=["Ada Lovelace"],
            abstract="Abstract.",
            categories=["cs.AI", "cs.LG"],
            primary_category="cs.LG",
            affiliation="INFN",
            link="https://arxiv.org/abs/2410.00001",
            published_at=datetime(2026, 10, 25, tzinfo=UTC),
            fetched_at=datetime(2026, 10, 25, tzinfo=UTC),
            embedding=PAPER_VECTOR,
        )
    )
    drawer = Drawer(
        user_id=headers["X-User-Id"],
        name="d",
        icon="label",
        prompt="p",
        created_at=datetime(2026, 10, 20, tzinfo=UTC),
        embedding=DRAWER_VECTOR,
    )
    session.add(drawer)
    session.flush()
    rematch(session)  # what the worker records when it embeds them
    return drawer


@pytest.mark.parametrize("path", ["/v1/feed", "/v1/drawers/{id}/feed"])
def test_feed_returns_one_shape(client, headers, drawer, path):
    response = client.get(path.format(id=drawer.id), headers=headers)

    assert response.status_code == 200
    assert response.json() == [
        {
            "external_id": "arxiv:2410.00001",
            "title": "Paper 1",
            "headline": None,  # not written yet: the app shows the title
            "authors": ["Ada Lovelace"],
            "abstract": "Abstract.",
            "categories": ["cs.AI", "cs.LG"],
            "primary_category": "cs.LG",
            "affiliation": "INFN",
            "link": "https://arxiv.org/abs/2410.00001",
            "published_at": "2026-10-25T00:00:00Z",
            "fetched_at": "2026-10-25T00:00:00Z",
            "source": "CS",
            "score": pytest.approx(0.9, abs=1e-4),
            "drawer_ids": [drawer.id],
            "top_pick": True,
            "lead": False,  # submitted long before now
            "key_figures": [],  # not read in full yet
            "has_code": None,
        }
    ]


@pytest.mark.parametrize("path", ["/v1/feed", "/v1/drawers/{id}/feed"])
def test_feed_reads_the_lead_as_of_the_given_time(client, headers, drawer, path):
    path = path.format(id=drawer.id)
    as_of = {"as_of": "2026-10-25T12:00:00Z"}  # half a day after the paper

    (paper,) = client.get(path, params=as_of, headers=headers).json()
    assert paper["lead"] is True
    assert client.get(path, params={"as_of": "soon"}, headers=headers).status_code == 422


@pytest.mark.parametrize("path", ["/v1/feed", "/v1/drawers/{id}/feed"])
def test_feed_validates_paging_and_requires_user(client, headers, drawer, path):
    path = path.format(id=drawer.id)

    assert client.get(path, params={"limit": 201}, headers=headers).status_code == 422
    assert client.get(path, params={"offset": -1}, headers=headers).status_code == 422
    assert client.get(path).status_code == 401


def test_other_users_or_unknown_drawer_is_404(client, headers, drawer):
    other = {"X-User-Id": client.post("/v1/users").json()["id"]}

    assert client.get(f"/v1/drawers/{drawer.id}/feed", headers=other).status_code == 404
    assert client.get("/v1/drawers/999999/feed", headers=headers).status_code == 404


def test_a_feed_paper_carries_its_headline_once_written(client, session, headers, drawer):
    session.query(Paper).one().headline = "Small models learn to fold proteins."
    session.flush()

    [paper] = client.get("/v1/feed", headers=headers).json()

    assert paper["headline"] == "Small models learn to fold proteins."


def test_a_feed_paper_carries_what_reading_it_in_full_left(client, session, headers, drawer):
    paper = session.query(Paper).one()
    paper.key_figures = [{"value": "93.4%", "label": "top-1 accuracy"}]
    paper.affiliation = "ETH Zurich"
    paper.has_code = True
    session.flush()

    [paper] = client.get("/v1/feed", headers=headers).json()

    assert paper["key_figures"] == [{"value": "93.4%", "label": "top-1 accuracy"}]
    assert (paper["affiliation"], paper["has_code"]) == ("ETH Zurich", True)
