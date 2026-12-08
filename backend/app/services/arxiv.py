"""arXiv: its search API (export.arxiv.org/api/query) read into paper entries, and the HTML
version of a paper (arxiv.org/html) read into its text."""

import html
import re
import time
import xml.etree.ElementTree as ET
from collections.abc import Callable
from dataclasses import dataclass
from datetime import datetime
from html.parser import HTMLParser

import httpx2

from app.services.latex import latex_to_unicode

API_URL = "https://export.arxiv.org/api/query"
# arXiv's terms: one request every three seconds, on a single connection.
REQUEST_INTERVAL_SECONDS = 3.0
# A top pick's text: the first version's HTML (LaTeXML), 404 when arXiv has none.
HTML_HOST = "arxiv.org"
HTML_URL = "https://arxiv.org/html/{id}v1"
# arxiv.org/robots.txt asks robots for a Crawl-delay of 15 seconds.
HTML_REQUEST_INTERVAL_SECONDS = 15.0

ATOM = "{http://www.w3.org/2005/Atom}"
ARXIV = "{http://arxiv.org/schemas/atom}"
OPENSEARCH = "{http://a9.com/-/spec/opensearch/1.1/}"
ENTRY_ID = re.compile(r"^https?://arxiv\.org/abs/(.+)v\d+$")  # the version is dropped
ERROR_ID = "https://arxiv.org/api/errors"


class ArxivError(Exception):
    """arXiv answered, but not with a page of papers."""


@dataclass(frozen=True)
class PaperEntry:
    external_id: str  # "arxiv:2410.12345", the same for every version
    title: str
    authors: list[str]
    abstract: str
    categories: list[str]
    link: str
    published_at: datetime  # first submission (v1), whatever version came back
    primary_category: str = ""  # "cs.AR"; arXiv always gives it
    comment: str | None = None  # the authors', for the latest version
    affiliation: str | None = None  # the first author's, joined with "; ", rarely given


@dataclass(frozen=True)
class Page:
    entries: list[PaperEntry]
    total: int  # matches of the query, over every page


def clean(text: str) -> str:
    """Strip HTML tags and entities, collapse whitespace."""
    # shortcut: paragraph breaks are lost, keep them if the UI needs them.
    return " ".join(html.unescape(re.sub(r"<[^>]+>", " ", text)).split())


def _text(element: ET.Element, path: str) -> str | None:
    found = element.find(path)
    return found.text if found is not None and found.text is not None else None


def _parse_entry(entry: ET.Element) -> PaperEntry | None:
    entry_id = _text(entry, f"{ATOM}id") or ""
    if entry_id == ERROR_ID:
        raise ArxivError(f"arXiv API error: {_text(entry, f'{ATOM}summary')}")
    match = ENTRY_ID.match(entry_id)
    published = _text(entry, f"{ATOM}published")
    if not match or not published:
        return None
    authors = entry.findall(f"{ATOM}author")
    primary = entry.find(f"{ARXIV}primary_category")
    first_affiliations = (
        [clean(a.text or "") for a in authors[0].findall(f"{ARXIV}affiliation")] if authors else []
    )
    comment = _text(entry, f"{ARXIV}comment")
    return PaperEntry(
        external_id=f"arxiv:{match[1]}",
        title=clean(_text(entry, f"{ATOM}title") or ""),
        authors=[latex_to_unicode(clean(_text(a, f"{ATOM}name") or "")) for a in authors],
        abstract=clean(_text(entry, f"{ATOM}summary") or ""),
        categories=[c.get("term") for c in entry.findall(f"{ATOM}category")],
        link=f"https://arxiv.org/abs/{match[1]}",
        published_at=datetime.fromisoformat(published),
        primary_category=(primary.get("term") or "") if primary is not None else "",
        comment=clean(comment) if comment else None,
        affiliation="; ".join(first_affiliations) or None,
    )


def parse_atom(content: bytes) -> Page:
    """Parse one page of the API. Entries without an id or a date are skipped."""
    try:
        root = ET.fromstring(content)
    except ET.ParseError as e:
        raise ArxivError(f"unreadable answer: {e}") from e
    if root.tag != f"{ATOM}feed":
        raise ArxivError(f"unreadable answer: root is {root.tag}")
    entries = (_parse_entry(e) for e in root.findall(f"{ATOM}entry"))
    total = _text(root, f"{OPENSEARCH}totalResults")
    return Page(entries=[e for e in entries if e is not None], total=int(total or 0))


class _LatexmlVisibleText(HTMLParser):
    """The visible text of a LaTeXML page: no head, scripts, styles or TeX annotations."""

    SKIPPED = {"head", "script", "style", "annotation", "annotation-xml"}

    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.chunks: list[str] = []
        self._skipping = 0

    def handle_starttag(self, tag, attrs):
        if tag in self.SKIPPED:
            self._skipping += 1

    def handle_endtag(self, tag):
        if tag in self.SKIPPED and self._skipping:
            self._skipping -= 1

    def handle_data(self, data):
        if not self._skipping:
            self.chunks.append(data)


def read_full_text(client: httpx2.Client, external_id: str) -> str | None:
    """The text of a paper's first version on arxiv.org/html, kept in memory only (ADR 0016).

    None when arXiv has no HTML version of it (404: no TeX source, or its conversion failed).
    """
    arxiv_id = external_id.removeprefix("arxiv:")
    try:
        response = client.get(HTML_URL.format(id=arxiv_id))
    except httpx2.HTTPError as e:
        raise ArxivError(f"HTML version of {arxiv_id}: {e}") from e
    if response.status_code == 404:
        return None
    if response.status_code != 200:
        raise ArxivError(f"HTML version of {arxiv_id}: HTTP {response.status_code}")
    parser = _LatexmlVisibleText()
    parser.feed(response.text)
    parser.close()
    return " ".join(" ".join(parser.chunks).split())


class ThrottledTransport(httpx2.BaseTransport):
    """Wait REQUEST_INTERVAL_SECONDS after the last answer before sending a request, and
    HTML_REQUEST_INTERVAL_SECONDS after the last answer from arxiv.org/html before reading
    another HTML version."""

    def __init__(
        self,
        transport: httpx2.BaseTransport,
        clock: Callable[[], float] = time.monotonic,
        sleep: Callable[[float], None] = time.sleep,
    ):
        self._transport, self._clock, self._sleep = transport, clock, sleep
        self._last: float | None = None
        self._last_html: float | None = None

    def handle_request(self, request: httpx2.Request) -> httpx2.Response:
        html = request.url.host == HTML_HOST and request.url.path.startswith("/html/")
        ready_at = [self._last + REQUEST_INTERVAL_SECONDS] if self._last is not None else []
        if html and self._last_html is not None:
            ready_at.append(self._last_html + HTML_REQUEST_INTERVAL_SECONDS)
        if ready_at:
            wait = max(ready_at) - self._clock()
            if wait > 0:
                self._sleep(wait)
        try:
            return self._transport.handle_request(request)
        finally:
            self._last = self._clock()
            if html:
                self._last_html = self._last

    def close(self) -> None:
        self._transport.close()


def api_client(
    transport: httpx2.BaseTransport | None = None,
    clock: Callable[[], float] = time.monotonic,
    sleep: Callable[[float], None] = time.sleep,
) -> httpx2.Client:
    """The worker's client: every request to arXiv, whatever the source, waits its turn."""
    transport = transport or httpx2.HTTPTransport(limits=httpx2.Limits(max_connections=1))
    return httpx2.Client(
        transport=ThrottledTransport(transport, clock, sleep),
        timeout=30,
        follow_redirects=True,
        headers={"User-Agent": "butine/0.1"},
    )
