from datetime import UTC, datetime
from pathlib import Path

import httpx2
import pytest

from app.services.arxiv import ArxivError, api_client, parse_atom, read_full_text

FIXTURES = Path(__file__).parent / "fixtures"


def atom(*entries: str) -> bytes:
    return (
        '<feed xmlns="http://www.w3.org/2005/Atom" xmlns:arxiv="http://arxiv.org/schemas/atom">'
        + "".join(entries)
        + "</feed>"
    ).encode()


def test_api_entries():
    page = parse_atom((FIXTURES / "arxiv-api.xml").read_bytes())

    assert page.total == 188829  # matches of the query, over every page
    first, cross_list, revised = page.entries

    assert first.external_id == "arxiv:2612.04125"
    assert first.title == "Status of the Mu2e experiment at Fermilab"
    assert first.authors == ["Paolo Girotti", "for the Mu2e Collaboration"]
    assert first.abstract.startswith("The Mu2e experiment at Fermilab will search")
    assert first.categories == ["hep-ex"]
    assert first.link == "https://arxiv.org/abs/2612.04125"
    assert first.published_at == datetime(2026, 12, 2, 16, 34, 31, tzinfo=UTC)
    assert first.primary_category == "hep-ex"
    assert first.comment.startswith("14th edition of the International Workshop")
    assert first.affiliation == (
        "INFN, Laboratori Nazionali di Frascati, Via Enrico Fermi 54, Frascati, Italy"
    )

    assert cross_list.categories == ["cond-mat.str-el", "hep-th"]
    assert cross_list.primary_category == "cond-mat.str-el"
    assert cross_list.comment is None
    assert cross_list.affiliation is None

    # The latest version comes back; its id loses the version, its date is the first one's.
    assert revised.external_id == "arxiv:2611.03511"
    assert revised.link == "https://arxiv.org/abs/2611.03511"
    assert revised.published_at == datetime(2026, 11, 2, 17, 46, 38, tzinfo=UTC)


def test_text_is_cleaned_and_latex_names_are_converted():
    (entry,) = parse_atom(
        atom(
            """<entry><id>http://arxiv.org/abs/hep-th/9901001v1</id>
            <title>A  wrapped
              title</title>
            <summary>We study &lt;i&gt;x&lt;/i&gt; &amp;amp; y.</summary>
            <published>1999-01-04T00:00:00Z</published>
            <author><name>{\\O}ystein Gullbrekken</name></author>
            <arxiv:primary_category term="hep-th"/></entry>"""
        )
    ).entries
    assert entry.external_id == "arxiv:hep-th/9901001"
    assert entry.title == "A wrapped title"
    assert entry.abstract == "We study x & y."
    assert entry.authors == ["Øystein Gullbrekken"]


def test_an_error_answer_raises():
    error = atom(
        "<entry><id>https://arxiv.org/api/errors</id><title>Error</title>"
        "<summary>start must be lower than 10000</summary></entry>"
    )
    with pytest.raises(ArxivError, match="start must be lower"):
        parse_atom(error)


def test_a_malformed_answer_raises():
    with pytest.raises(ArxivError):
        parse_atom(b"<html><body>Service unavailable")


def test_an_empty_answer_has_no_entries():
    assert parse_atom(atom()).entries == []


def test_an_entry_without_primary_category_or_affiliation_gets_empty_values():
    (entry,) = parse_atom(
        atom(
            """<entry><id>http://arxiv.org/abs/2612.00001v1</id><title>T</title>
            <summary>S</summary><published>2026-12-01T00:00:00Z</published></entry>"""
        )
    ).entries
    assert (entry.primary_category, entry.affiliation) == ("", None)


LATEXML = b"""<!DOCTYPE html><html><head><title>Paper</title>
<style>.ltx_title { color: red }</style><script>var tracker = 1;</script></head>
<body><article class="ltx_document"><h1 class="ltx_title">A Paper</h1>
<div class="ltx_authors">Ada Lovelace<br/>ETH Zurich</div>
<p class="ltx_p">We reach <math alttext="93.4\\%"><semantics><mn>93.4</mn>
<annotation encoding="application/x-tex">93.4\\%</annotation></semantics></math> accuracy
&amp; release the code at https://github.com/ada/paper.</p></article></body></html>"""


class FakeArxivHtml:
    """arxiv.org/html: the papers it has a version of, answered at fake times."""

    def __init__(self, pages: dict[str, bytes], status: int = 200):
        self.pages, self.status = pages, status
        self.clock = 100.0
        self.sent: list[tuple[float, str]] = []

    def handle(self, request: httpx2.Request) -> httpx2.Response:
        self.sent.append((self.clock, request.url.path))
        self.clock += 0.5  # the answer takes half a second
        if self.status != 200:
            return httpx2.Response(self.status)
        page = self.pages.get(request.url.path.removeprefix("/html/"))
        if page is None:
            return httpx2.Response(404, text="No HTML for this paper")
        return httpx2.Response(200, content=page)

    def sleep(self, seconds: float) -> None:
        self.clock += seconds

    def client(self) -> httpx2.Client:
        return api_client(httpx2.MockTransport(self.handle), lambda: self.clock, self.sleep)


def test_reads_the_text_of_the_first_version():
    arxiv = FakeArxivHtml({"2410.12345v1": LATEXML})

    text = read_full_text(arxiv.client(), "arxiv:2410.12345")

    assert text == (
        "A Paper Ada Lovelace ETH Zurich We reach 93.4 accuracy "
        "& release the code at https://github.com/ada/paper."
    )


def test_a_paper_without_html_version_has_no_text():
    assert read_full_text(FakeArxivHtml({}).client(), "arxiv:2410.12345") is None


def test_an_html_failure_raises():
    with pytest.raises(ArxivError):
        read_full_text(FakeArxivHtml({}, status=503).client(), "arxiv:2410.12345")


def test_html_reads_are_fifteen_seconds_apart_and_api_calls_three():
    arxiv = FakeArxivHtml({})
    client = arxiv.client()

    for id_ in ("2410.1", "2410.2"):
        read_full_text(client, f"arxiv:{id_}")
        client.get("https://export.arxiv.org/api/query")

    (html1, _), (api1, _), (html2, _), (api2, _) = arxiv.sent
    assert 3 <= api1 - html1 < 15
    assert html2 - html1 >= 15
    assert 3 <= api2 - html2 < 15
