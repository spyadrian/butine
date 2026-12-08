import uuid

import numpy as np
from sqlalchemy import select

from app.models import Drawer, Match, Paper, Source, User
from app.services import embeddings
from app.services.embeddings import embed_pending


class FakeEmbedder:
    """Return [3, 4, 0, …] for every text and remember each call's texts."""

    def __init__(self):
        self.calls: list[list[str]] = []

    def __call__(self, texts: list[str]):
        self.calls.append(list(texts))
        return [[3.0, 4.0] + [0.0] * 382 for _ in texts]


def add_paper(session, n: int, source: Source) -> Paper:
    paper = Paper(
        external_id=f"arxiv:2410.{n}",
        source_id=source.id,
        version=1,
        title=f"Title {n}",
        authors=[],
        abstract=f"Abstract {n}",
        categories=[],
        link=f"https://arxiv.org/abs/2410.{n}",
    )
    session.add(paper)
    return paper


def setup(session, papers: int) -> Drawer:
    source = Source(slug="cs", name="cs", url="https://feeds.example/cs", kind="arxiv")
    user = User(id=uuid.uuid4())
    session.add_all([source, user])
    session.flush()
    for n in range(papers):
        add_paper(session, n, source)
    drawer = Drawer(user_id=user.id, name="p", icon="label", prompt="protein folding")
    session.add(drawer)
    session.flush()
    return drawer


def test_fills_drawers_then_papers_with_normalized_vectors(session):
    drawer = setup(session, papers=2)
    embed = FakeEmbedder()

    embedded = embed_pending(session, embed, batch_limit=10)

    assert embedded == 2
    assert embed.calls[0] == ["protein folding"]
    assert sorted(embed.calls[1]) == ["Title 0\n\nAbstract 0", "Title 1\n\nAbstract 1"]
    session.expire_all()
    for row in [drawer, *session.scalars(select(Paper))]:
        assert np.allclose(row.embedding[:2], [0.6, 0.8])


def test_respects_batch_limit_and_skips_embedded_rows(session):
    setup(session, papers=5)
    embed = FakeEmbedder()

    assert embed_pending(session, embed, batch_limit=3) == 3
    assert embed_pending(session, embed, batch_limit=3) == 2
    assert embed_pending(session, embed, batch_limit=3) == 0

    assert [len(texts) for texts in embed.calls] == [1, 3, 2]  # the drawer only once


def test_drawer_created_mid_batch_waits_one_chunk(session, monkeypatch):
    monkeypatch.setattr(embeddings, "COMMIT_EVERY", 1)
    drawer = setup(session, papers=3)
    fake = FakeEmbedder()

    def embed(texts):
        if len(fake.calls) == 1:  # while the first paper is being embedded
            session.add(Drawer(user_id=drawer.user_id, name="p", icon="label", prompt="new drawer"))
        return fake(texts)

    embed_pending(session, embed, batch_limit=10)

    assert fake.calls[2] == ["new drawer"]
    assert len(fake.calls) == 5


def recorded(session) -> set[tuple[int, int]]:
    return {tuple(row) for row in session.execute(select(Match.drawer_id, Match.paper_id))}


def test_records_the_matches_of_drawers_and_papers_it_embeds(session):
    drawer = setup(session, papers=1)  # same vector for every text: everything matches
    embed_pending(session, FakeEmbedder(), batch_limit=10)
    (paper,) = session.scalars(select(Paper))
    assert recorded(session) == {(drawer.id, paper.id)}

    later = Drawer(user_id=drawer.user_id, name="q", icon="label", prompt="later")
    session.add(later)
    new = add_paper(session, 1, session.get(Source, paper.source_id))
    session.flush()
    embed_pending(session, FakeEmbedder(), batch_limit=10)

    assert recorded(session) == {
        (drawer.id, paper.id),
        (drawer.id, new.id),
        (later.id, paper.id),  # a new drawer gets the papers already there
        (later.id, new.id),
    }
