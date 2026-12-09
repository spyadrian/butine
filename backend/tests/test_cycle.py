import math
import uuid
from datetime import timedelta

from sqlalchemy import func, select, text

from app.models import Base, Drawer, Match, Paper, User
from app.services import cycle as cycle_module
from app.services import embeddings
from app.services.cycle import run_cycle
from app.services.llm import KeyFigure, TopPickReading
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


READING = TopPickReading(
    key_figures=[KeyFigure("93.4%", "top-1 accuracy"), KeyFigure("4x", "less memory")],
    affiliation="ETH Zurich",
    has_code=True,
)


class FakeLLM:
    """Write "Headline: <title>" for each paper, read every top pick as READING, and remember
    the titles and texts it was given."""

    def __init__(self, headline=lambda title: f"Headline: {title}", reading=lambda title: READING):
        self.headline, self.reading = headline, reading
        self.titles: list[str] = []
        self.read: list[tuple[str, str | None]] = []  # (title, full text) of each top pick read

    def write_headline(self, title: str, abstract: str) -> str | None:
        self.titles.append(title)
        return self.headline(title)

    def read_top_pick(self, title: str, abstract: str, full_text: str | None):
        self.read.append((title, full_text))
        return self.reading(title)


def add_drawer(session) -> None:
    """A drawer the cycle embeds like every paper, so it matches each one (FakeEmbedder)."""
    user = User(id=uuid.uuid4())
    session.add(user)
    session.flush()
    session.add(Drawer(user_id=user.id, name="d", icon="label", prompt="p"))
    session.flush()


def add_frozen_drawer_only(session) -> None:
    """A Free user whose two active drawers keep nothing, and whose frozen third one, already
    embedded, keeps every paper."""
    user = User(id=uuid.uuid4())
    session.add(user)
    session.flush()
    elsewhere = [0.0, 0.0, 1.0] + [0.0] * 381  # orthogonal to every FakeEmbedder vector
    for days, embedding in ((3, elsewhere), (2, elsewhere), (1, [0.6, 0.8] + [0.0] * 382)):
        session.add(
            Drawer(
                user_id=user.id,
                name="d",
                icon="label",
                prompt="p",
                created_at=ago(hours=24 * days),
                embedding=embedding,
            )
        )
    session.flush()


def add_unmatched_paper(session, title: str, similarity: float = 0.0) -> None:
    """An embedded paper at `similarity` of every FakeEmbedder vector: 0, no drawer keeps it."""
    rest = math.sqrt(1 - similarity**2)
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
            embedding=[0.6 * similarity, 0.8 * similarity, rest] + [0.0] * 381,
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


def test_a_paper_kept_only_by_a_frozen_drawer_gets_no_headline_and_is_not_read(session):
    add_source(session, "cs")
    add_frozen_drawer_only(session)
    arxiv = arxiv_with("2410.1")
    arxiv.html["2410.1"] = FULL_TEXT
    llm = FakeLLM()

    cycle = run_cycle(session, arxiv.client(), FakeEmbedder(), llm)

    assert session.scalar(select(func.count()).select_from(Match)) == 1  # recorded all the same
    assert (llm.titles, llm.read, arxiv.html_reads()) == ([], [], [])
    assert (cycle.headlines_written, cycle.pending_headlines) == (0, 0)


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


def test_a_paper_answered_off_format_three_times_leaves_the_queue(session):
    add_source(session, "cs")
    add_drawer(session)
    rejected = FakeLLM(lambda title: None)
    run_cycle(session, arxiv_with("2410.1").client(), FakeEmbedder(), rejected)
    run_cycle(session, FakeArxiv().client(), FakeEmbedder(), rejected)

    third = run_cycle(session, FakeArxiv().client(), FakeEmbedder(), rejected)
    assert third.pending_headlines == 0
    fourth = run_cycle(session, FakeArxiv().client(), FakeEmbedder(), FakeLLM())

    assert rejected.titles == ["T", "T", "T"]
    assert (fourth.headlines_written, fourth.pending_headlines) == (0, 0)
    assert headlines(session) == {"T": None}


def test_provider_failures_do_not_take_a_paper_out_of_the_queue(session):
    def down(title):
        raise RuntimeError("API down")

    add_source(session, "cs")
    add_drawer(session)
    run_cycle(session, arxiv_with("2410.1").client(), FakeEmbedder(), FakeLLM(down))
    for _ in range(3):
        run_cycle(session, FakeArxiv().client(), FakeEmbedder(), FakeLLM(down))

    cycle = run_cycle(session, FakeArxiv().client(), FakeEmbedder(), FakeLLM())

    assert headlines(session) == {"T": "Headline: T"}
    assert cycle.headlines_written == 1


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


FULL_TEXT = "<html><body><p>Our secret sauce reaches 93.4% top-1 accuracy.</p></body></html>"
STORED_KEY_FIGURES = [
    {"value": "93.4%", "label": "top-1 accuracy"},
    {"value": "4x", "label": "less memory"},
]


def readings(session) -> dict[str, tuple]:
    """By title: (key figures, affiliation, has code, read)."""
    rows = session.execute(
        select(
            Paper.title,
            Paper.key_figures,
            Paper.affiliation,
            Paper.has_code,
            Paper.top_pick_read_at.is_not(None),
        )
    )
    return {title: tuple(rest) for title, *rest in rows}


def stored_anywhere(session, phrase: str) -> bool:
    """Whether any row of any table holds the phrase."""
    for table in Base.metadata.sorted_tables:
        rows = session.scalars(text(f"SELECT t::text FROM {table.name} t"))
        if any(phrase in row for row in rows):
            return True
    return False


def test_a_top_pick_is_read_in_full_and_only_what_was_read_from_it_is_kept(session):
    add_source(session, "cs")
    add_drawer(session)
    add_unmatched_paper(session, "Close", similarity=0.83)  # a match, not a top pick
    arxiv = FakeArxiv()
    api_affiliation = "<author><name>A</name><arxiv:affiliation>INFN</arxiv:affiliation></author>"
    arxiv.add("cs", "2410.1", ago(hours=1), title="Top", extra=api_affiliation)
    arxiv.html["2410.1"] = FULL_TEXT
    llm = FakeLLM()

    cycle = run_cycle(session, arxiv.client(), FakeEmbedder(), llm)

    assert cycle.errors == 0
    assert arxiv.html_reads() == ["/html/2410.1v1"]
    assert llm.read == [("Top", "Our secret sauce reaches 93.4% top-1 accuracy.")]
    assert readings(session) == {
        "Top": (STORED_KEY_FIGURES, "ETH Zurich", True, True),  # the text's affiliation wins
        "Close": (None, None, None, False),
    }
    assert not stored_anywhere(session, "secret sauce")


def test_a_top_pick_is_read_once(session):
    add_source(session, "cs")
    add_drawer(session)
    arxiv = arxiv_with("2410.1")
    arxiv.html["2410.1"] = FULL_TEXT
    llm = FakeLLM()

    run_cycle(session, arxiv.client(), FakeEmbedder(), llm)
    run_cycle(session, arxiv.client(), FakeEmbedder(), llm)

    assert len(llm.read) == 1
    assert len(arxiv.html_reads()) == 1


def test_a_top_pick_without_html_version_is_read_from_its_abstract(session):
    add_source(session, "cs")
    add_drawer(session)
    arxiv = FakeArxiv()
    arxiv.add("cs", "2410.1", ago(hours=1), title="PDF only")
    llm = FakeLLM()

    cycle = run_cycle(session, arxiv.client(), FakeEmbedder(), llm)

    assert cycle.errors == 0
    assert arxiv.html_reads() == ["/html/2410.1v1"]
    assert llm.read == [("PDF only", None)]
    assert readings(session) == {"PDF only": (STORED_KEY_FIGURES, "ETH Zurich", True, True)}


def test_a_top_pick_with_no_telling_number_is_kept_without_key_figures(session):
    add_source(session, "cs")
    add_drawer(session)
    arxiv = arxiv_with("2410.1")
    arxiv.html["2410.1"] = FULL_TEXT
    theory = TopPickReading(key_figures=[], affiliation=None, has_code=None)

    run_cycle(session, arxiv.client(), FakeEmbedder(), FakeLLM(reading=lambda title: theory))

    assert readings(session) == {"T": ([], None, None, True)}


def test_a_setting_reads_the_abstract_alone(session, monkeypatch):
    monkeypatch.setattr(cycle_module, "TOP_PICK_FULL_TEXT", False)
    add_source(session, "cs")
    add_drawer(session)
    arxiv = FakeArxiv()
    arxiv.add("cs", "2410.1", ago(hours=1), title="Top")
    arxiv.html["2410.1"] = FULL_TEXT
    llm = FakeLLM()

    run_cycle(session, arxiv.client(), FakeEmbedder(), llm)

    assert arxiv.html_reads() == []
    assert llm.read == [("Top", None)]
    assert readings(session) == {"Top": (STORED_KEY_FIGURES, "ETH Zurich", True, True)}


def test_top_pick_reads_are_capped_per_pass_newest_first(session, monkeypatch):
    monkeypatch.setattr(cycle_module, "TOP_PICK_READ_LIMIT", 2)
    add_source(session, "cs")
    add_drawer(session)
    arxiv = FakeArxiv()
    for hours, title in ((3, "Oldest"), (1, "Newest"), (2, "Middle")):
        arxiv.add("cs", f"2410.{hours}", ago(hours=hours), title=title)
        arxiv.html[f"2410.{hours}"] = FULL_TEXT
    llm = FakeLLM()

    cycle = run_cycle(session, arxiv.client(), FakeEmbedder(), llm)

    assert [title for title, _ in llm.read] == ["Newest", "Middle"]
    assert cycle.top_picks_read == 2
    run_cycle(session, arxiv.client(), FakeEmbedder(), llm)
    assert [title for title, _ in llm.read][2:] == ["Oldest"]


def test_an_llm_failure_while_reading_counts_one_error_and_is_retried(session):
    def down(title):
        raise RuntimeError("API down")

    add_source(session, "cs")
    add_drawer(session)
    arxiv = arxiv_with("2410.1")
    arxiv.html["2410.1"] = FULL_TEXT

    cycle = run_cycle(session, arxiv.client(), FakeEmbedder(), FakeLLM(reading=down))

    assert (cycle.errors, cycle.headlines_written, cycle.top_picks_read) == (1, 1, 0)
    assert readings(session) == {"T": (None, None, None, False)}
    run_cycle(session, arxiv.client(), FakeEmbedder(), FakeLLM())
    assert readings(session) == {"T": (STORED_KEY_FIGURES, "ETH Zurich", True, True)}


def test_an_arxiv_failure_while_reading_counts_one_error_and_is_retried(session):
    add_source(session, "cs")
    add_drawer(session)
    arxiv = arxiv_with("2410.1")
    arxiv.html["2410.1"] = FULL_TEXT
    arxiv.html_down = True
    llm = FakeLLM()

    cycle = run_cycle(session, arxiv.client(), FakeEmbedder(), llm)

    assert cycle.errors == 1
    assert llm.read == []
    arxiv.html_down = False
    run_cycle(session, arxiv.client(), FakeEmbedder(), llm)
    assert readings(session)["T"][3] is True


def test_a_reading_off_format_is_dropped_and_retried_next_pass(session):
    add_source(session, "cs")
    add_drawer(session)
    arxiv = arxiv_with("2410.1")
    arxiv.html["2410.1"] = FULL_TEXT

    cycle = run_cycle(session, arxiv.client(), FakeEmbedder(), FakeLLM(reading=lambda t: None))

    assert cycle.errors == 0
    assert readings(session) == {"T": (None, None, None, False)}
    run_cycle(session, arxiv.client(), FakeEmbedder(), FakeLLM())
    assert readings(session)["T"][3] is True


def test_a_top_pick_read_off_format_three_times_leaves_the_queue(session):
    add_source(session, "cs")
    add_drawer(session)
    arxiv = arxiv_with("2410.1")
    arxiv.html["2410.1"] = FULL_TEXT
    rejected = FakeLLM(reading=lambda title: None)

    for _ in range(4):
        run_cycle(session, arxiv.client(), FakeEmbedder(), rejected)
    run_cycle(session, arxiv.client(), FakeEmbedder(), FakeLLM())

    assert len(rejected.read) == 3
    assert readings(session) == {"T": (None, None, None, False)}


def test_without_an_llm_top_picks_are_not_read(session):
    add_source(session, "cs")
    add_drawer(session)
    arxiv = arxiv_with("2410.1")
    arxiv.html["2410.1"] = FULL_TEXT

    cycle = run_cycle(session, arxiv.client(), FakeEmbedder(), None)

    assert cycle.errors == 0
    assert arxiv.html_reads() == []
