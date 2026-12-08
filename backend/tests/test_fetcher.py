import re
import uuid
from datetime import UTC, datetime, timedelta
from xml.sax.saxutils import escape

import httpx2
import pytest
from sqlalchemy import select

from app.models import Drawer, Match, Paper, Source, User
from app.services import fetcher
from app.services.arxiv import api_client
from app.services.fetcher import FetchCounts, fetch_due_sources


def ago(**delta) -> datetime:
    return datetime.now(UTC) - timedelta(**delta)


class FakeArxiv:
    """The search API over a few papers per query: date range, newest first, pages."""

    def __init__(self):
        self.papers: dict[str, list[tuple[str, datetime, str]]] = {}
        self.requests: list[httpx2.Request] = []
        self.failing_pages: set[tuple[str, int]] = set()  # (query, start) answered 500
        self.down: set[str] = set()  # queries whose connection fails
        self.extras: dict[str, str] = {}  # raw XML added to a paper's entry, by id
        self.html: dict[str, str] = {}  # arxiv.org/html pages, by id; any other id: 404
        self.html_down = False  # arxiv.org/html answers 503

    def html_reads(self) -> list[str]:
        """The paths of the HTML versions asked for, in order."""
        return [r.url.path for r in self.requests if r.url.path.startswith("/html/")]

    def add(
        self, query: str, id_: str, published: datetime, title: str = "T", extra: str = ""
    ) -> None:
        self.papers.setdefault(query, []).append((id_, published, title))
        self.extras[id_] = extra

    def client(self) -> httpx2.Client:
        return httpx2.Client(transport=httpx2.MockTransport(self.handle))

    def handle(self, request: httpx2.Request) -> httpx2.Response:
        self.requests.append(request)
        if request.url.path.startswith("/html/"):
            if self.html_down:
                return httpx2.Response(503)
            page = self.html.get(request.url.path.removeprefix("/html/").removesuffix("v1"))
            return httpx2.Response(404) if page is None else httpx2.Response(200, text=page)
        params = request.url.params
        query, low, high = re.fullmatch(
            r"(.+) AND submittedDate:\[(\d{12}) TO (\d{12})\]", params["search_query"]
        ).groups()
        start, size = int(params["start"]), int(params["max_results"])
        if query in self.down:
            raise httpx2.ConnectError("down", request=request)
        if (query, start) in self.failing_pages or start >= fetcher.MAX_START:
            return httpx2.Response(500, content=atom([], 0))
        low = datetime.strptime(low, "%Y%m%d%H%M").replace(tzinfo=UTC)
        high = datetime.strptime(high, "%Y%m%d%H%M").replace(tzinfo=UTC) + timedelta(minutes=1)
        hits = sorted(
            (p for p in self.papers.get(query, []) if low <= p[1] < high),
            key=lambda p: p[1],
            reverse=True,
        )
        page = hits[start : start + size]
        return httpx2.Response(200, content=atom(page, len(hits), self.extras))


def arxiv_with(*ids: str) -> FakeArxiv:
    """A fake arXiv whose query "cs" finds these papers, submitted an hour apart."""
    arxiv = FakeArxiv()
    for i, id_ in enumerate(ids):
        arxiv.add("cs", id_, ago(hours=i + 1))
    return arxiv


def atom(
    papers: list[tuple[str, datetime, str]], total: int, extras: dict[str, str] | None = None
) -> bytes:
    entries = "".join(
        f"<entry><id>http://arxiv.org/abs/{id_}v1</id><title>{escape(title)}</title>"
        f"<summary>Abstract.</summary><published>{published.isoformat()}</published>"
        f"{(extras or {}).get(id_) or '<author><name>A. Author</name></author>'}</entry>"
        for id_, published, title in papers
    )
    return (
        '<feed xmlns="http://www.w3.org/2005/Atom" '
        'xmlns:arxiv="http://arxiv.org/schemas/atom" '
        'xmlns:opensearch="http://a9.com/-/spec/opensearch/1.1/">'
        f"<opensearch:totalResults>{total}</opensearch:totalResults>{entries}</feed>"
    ).encode()


def add_source(session, slug: str, **fields) -> Source:
    source = Source(slug=slug, name=slug, query=slug, kind="arxiv", **fields)
    session.add(source)
    session.flush()
    return source


def make_due(session) -> None:
    for source in session.scalars(select(Source)):
        source.next_fetch_at = ago(seconds=1)


def external_ids(session) -> list[str]:
    return list(session.scalars(select(Paper.external_id).order_by(Paper.external_id)))


@pytest.fixture
def small_pages(monkeypatch):
    monkeypatch.setattr(fetcher, "PAGE_SIZE", 2)


def test_a_first_read_goes_back_backfill_days(session, monkeypatch):
    monkeypatch.setattr(fetcher, "BACKFILL_DAYS", 7)
    add_source(session, "cs")
    arxiv = FakeArxiv()
    arxiv.add("cs", "2612.1", ago(days=1))
    arxiv.add("cs", "2612.2", ago(days=6, hours=23))
    arxiv.add("cs", "2611.9", ago(days=7, hours=1))

    fetch_due_sources(session, arxiv.client())

    assert external_ids(session) == ["arxiv:2612.1", "arxiv:2612.2"]


def test_a_later_read_stops_at_the_source_watermark(session):
    add_source(session, "cs")
    arxiv = FakeArxiv()
    arxiv.add("cs", "2612.1", ago(days=3))
    fetch_due_sources(session, arxiv.client())
    arxiv.add("cs", "2612.2", ago(hours=1))  # new
    arxiv.add("cs", "2612.3", ago(days=4, hours=2))  # indexed too late, before the margin
    arxiv.add("cs", "2612.4", ago(days=3, hours=12))  # indexed late, within the margin

    make_due(session)
    fetch_due_sources(session, arxiv.client())

    assert external_ids(session) == ["arxiv:2612.1", "arxiv:2612.2", "arxiv:2612.4"]


def test_a_read_over_several_pages_gets_every_paper_once(session, small_pages):
    add_source(session, "cs")
    arxiv = FakeArxiv()
    for i in range(5):
        arxiv.add("cs", f"2612.{i}", ago(hours=i))

    counts = fetch_due_sources(session, arxiv.client())

    assert external_ids(session) == [f"arxiv:2612.{i}" for i in range(5)]
    assert counts.new_papers == 5


def test_a_read_past_the_api_offset_cap_goes_on_in_an_older_date_range(
    session, small_pages, monkeypatch
):
    monkeypatch.setattr(fetcher, "MAX_START", 4)  # arXiv's is 10,000
    add_source(session, "cs")
    arxiv = FakeArxiv()
    for i in range(9):
        arxiv.add("cs", f"2612.{i}", ago(hours=3 * i))

    fetch_due_sources(session, arxiv.client())

    assert external_ids(session) == [f"arxiv:2612.{i}" for i in range(9)]


def test_a_failure_in_the_middle_of_a_read_does_not_move_the_watermark(session, small_pages):
    source = add_source(session, "cs", last_submitted_at=ago(days=5))
    arxiv = FakeArxiv()
    for id_, age in [("2612.1", ago(hours=1)), ("2612.2", ago(days=2)), ("2612.3", ago(days=3))]:
        arxiv.add("cs", id_, age)
    arxiv.failing_pages.add(("cs", 2))

    first = fetch_due_sources(session, arxiv.client())
    arxiv.failing_pages.clear()
    make_due(session)
    fetch_due_sources(session, arxiv.client())

    assert first.errors == 1
    assert source.consecutive_failures == 0
    assert external_ids(session) == ["arxiv:2612.1", "arxiv:2612.2", "arxiv:2612.3"]


def test_requests_are_three_seconds_apart_across_sources(session):
    add_source(session, "cs")
    add_source(session, "math")
    arxiv = FakeArxiv()
    clock = [100.0]
    sent_at = []

    def handle(request):
        sent_at.append(clock[0])
        clock[0] += 0.5  # the answer takes half a second
        return arxiv.handle(request)

    def sleep(seconds):
        clock[0] += seconds

    client = api_client(httpx2.MockTransport(handle), clock=lambda: clock[0], sleep=sleep)
    fetch_due_sources(session, client)
    make_due(session)
    fetch_due_sources(session, client)

    assert len(sent_at) == 4
    assert all(b - a >= 3 for a, b in zip(sent_at, sent_at[1:], strict=False))


def test_paper_in_two_archives_is_stored_once(session):
    cs = add_source(session, "cs")
    add_source(session, "math")
    arxiv = FakeArxiv()
    arxiv.add("cs", "2612.1", ago(hours=1))
    arxiv.add("math", "2612.1", ago(hours=1))

    fetch_due_sources(session, arxiv.client())

    (paper,) = session.scalars(select(Paper))
    assert paper.source_id == cs.id


def test_a_paper_keeps_its_primary_category_comment_and_first_author_affiliation(session):
    add_source(session, "cs")
    arxiv = FakeArxiv()
    arxiv.add(
        "cs",
        "2612.1",
        ago(hours=1),
        extra='<arxiv:primary_category term="cs.AR"/>'
        "<arxiv:comment>12 pages, 4 figures</arxiv:comment>"
        "<author><name>A</name><arxiv:affiliation>INFN</arxiv:affiliation>"
        "<arxiv:affiliation>CERN</arxiv:affiliation></author>"
        "<author><name>B</name><arxiv:affiliation>MIT</arxiv:affiliation></author>",
    )
    arxiv.add(
        "cs",
        "2612.2",
        ago(hours=2),
        extra='<arxiv:primary_category term="stat.ML"/>'
        "<author><name>A</name></author>"
        "<author><name>B</name><arxiv:affiliation>MIT</arxiv:affiliation></author>",
    )

    fetch_due_sources(session, arxiv.client())

    first, second = session.scalars(select(Paper).order_by(Paper.external_id))
    assert (first.primary_category, first.comment, first.affiliation) == (
        "cs.AR",
        "12 pages, 4 figures",
        "INFN; CERN",
    )
    assert (second.primary_category, second.comment, second.affiliation) == ("stat.ML", None, None)


def test_a_known_paper_is_left_as_it_is(session):
    # Received by RSS before the switch to the API, under the same external_id.
    source = add_source(session, "cs")
    received = datetime(2026, 10, 20, tzinfo=UTC)
    paper = Paper(
        external_id="arxiv:2612.1",
        source_id=source.id,
        title="Old title",
        authors=[],
        abstract="A",
        categories=[],
        link="https://arxiv.org/abs/2612.1",
        fetched_at=received,  # an older reception, so a reset would show
        embedding=[1.0] * 384,
    )
    session.add(paper)
    user = User(id=uuid.uuid4())
    session.add(user)
    session.flush()
    drawer = Drawer(user_id=user.id, name="d", icon="label", prompt="p")
    session.add(drawer)
    session.flush()
    session.add(Match(drawer_id=drawer.id, paper_id=paper.id, score=0.9))
    session.flush()
    arxiv = FakeArxiv()
    arxiv.add("cs", "2612.1", ago(hours=1), "New title")

    counts = fetch_due_sources(session, arxiv.client())

    session.refresh(paper)
    assert external_ids(session) == ["arxiv:2612.1"]
    assert paper.title == "Old title"
    assert paper.embedding is not None
    assert paper.fetched_at == received  # not New again
    assert session.scalars(select(Match.paper_id)).all() == [paper.id]
    assert counts.new_papers == 0


def test_a_source_is_read_again_three_hours_later(session):
    source = add_source(session, "cs")
    fetch_due_sources(session, FakeArxiv().client())
    assert ago(hours=-3, minutes=1) < source.next_fetch_at <= ago(hours=-3)


def test_source_not_due_is_not_fetched(session):
    add_source(session, "cs", next_fetch_at=ago(minutes=-5))
    add_source(session, "off", active=False)
    arxiv = FakeArxiv()

    fetch_due_sources(session, arxiv.client())

    assert arxiv.requests == []


def failing(status: int = 500) -> httpx2.Client:
    return httpx2.Client(transport=httpx2.MockTransport(lambda request: httpx2.Response(status)))


def test_backoff_grows_and_is_capped(session):
    source = add_source(session, "cs")
    delays = []
    for _ in range(8):
        make_due(session)
        start = datetime.now(UTC)
        fetch_due_sources(session, failing())
        delays.append(round((source.next_fetch_at - start) / timedelta(minutes=1)))

    assert delays == [30, 60, 120, 240, 480, 960, 1440, 1440]
    assert source.consecutive_failures == 8
    assert "500" in source.last_error


def test_tenth_failure_deactivates_source(session):
    source = add_source(session, "cs", consecutive_failures=9)
    not_atom = httpx2.MockTransport(lambda request: httpx2.Response(200, content=b"oops"))
    fetch_due_sources(session, httpx2.Client(transport=not_atom))
    assert (source.active, source.consecutive_failures) == (False, 10)
    assert "unreadable answer" in source.last_error


def test_a_source_of_another_kind_is_a_source_error(session):
    # A former bioRxiv source: its query is not an arXiv one and must not be sent as such.
    source = add_source(session, "biorxiv-genomics")
    source.kind = "biorxiv"
    arxiv = FakeArxiv()
    arxiv.add("biorxiv-genomics", "2612.1", ago(hours=1))

    counts = fetch_due_sources(session, arxiv.client())

    assert counts.errors == 1
    assert external_ids(session) == []
    assert source.consecutive_failures == 1
    assert source.next_fetch_at > datetime.now(UTC) + timedelta(minutes=29)
    assert "biorxiv" in source.last_error


def test_success_resets_failures(session):
    source = add_source(session, "cs", consecutive_failures=3)
    fetch_due_sources(session, FakeArxiv().client())
    assert source.consecutive_failures == 0


def test_failing_source_does_not_stop_others(session):
    broken = add_source(session, "broken")
    add_source(session, "cs")
    arxiv = FakeArxiv()
    arxiv.down.add("broken")
    arxiv.add("cs", "2612.1", ago(hours=1))

    fetch_due_sources(session, arxiv.client())

    assert broken.consecutive_failures == 1
    assert external_ids(session) == ["arxiv:2612.1"]


def test_cycle_counts_new_papers_and_errors(session):
    add_source(session, "cs")
    add_source(session, "broken")
    arxiv = FakeArxiv()
    arxiv.down.add("broken")
    arxiv.add("cs", "2612.1", ago(hours=2))
    first = fetch_due_sources(session, arxiv.client())
    arxiv.down.clear()
    arxiv.add("cs", "2612.2", ago(hours=1))
    make_due(session)

    second = fetch_due_sources(session, arxiv.client())

    assert first == FetchCounts(feeds_polled=2, new_papers=1, errors=1)
    assert second == FetchCounts(feeds_polled=2, new_papers=1, errors=0)
