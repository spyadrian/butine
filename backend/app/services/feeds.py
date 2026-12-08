import html
import re
from dataclasses import dataclass
from datetime import UTC, datetime

import feedparser

from app.services.latex import latex_to_unicode


class FeedError(Exception):
    pass


@dataclass(frozen=True)
class PaperEntry:
    external_id: str  # "arxiv:2410.12345", without the version
    version: int
    title: str
    authors: list[str]
    abstract: str
    categories: list[str]
    link: str
    published_at: datetime | None


ARXIV_ID = re.compile(r"^oai:arXiv\.org:(.+)v(\d+)$")
ARXIV_PREAMBLE = re.compile(r"^arXiv:\S+ Announce Type: \S+ Abstract: ")
ARXIV_AUTHOR_SEP = re.compile(r",\s*(?![^()]*\))")  # commas outside parentheses
ARXIV_AFFILIATION = re.compile(r"\s*\([^()]*\)?$")  # "(Dept, Univ)" ending a name


def clean(text: str) -> str:
    """Strip HTML tags and entities, collapse whitespace."""
    # shortcut: paragraph breaks are lost, keep them if the UI needs them.
    return " ".join(html.unescape(re.sub(r"<[^>]+>", " ", text)).split())


def split_arxiv_authors(raw: str) -> list[str]:
    """Split an arXiv author line, dropping trailing affiliations; "A (B) C" stays."""
    names = (ARXIV_AFFILIATION.sub("", a.strip()) for a in ARXIV_AUTHOR_SEP.split(raw))
    return [latex_to_unicode(n) for n in names if n]


def published_at(entry) -> datetime | None:
    parsed = entry.get("published_parsed") or entry.get("updated_parsed")
    return datetime(*parsed[:6], tzinfo=UTC) if parsed else None


def parse_arxiv(entry, feed) -> PaperEntry | None:
    match = ARXIV_ID.match(entry.get("id", ""))
    if not match:
        return None
    return PaperEntry(
        external_id=f"arxiv:{match[1]}",
        version=int(match[2]),
        title=clean(entry.get("title", "")),
        authors=split_arxiv_authors(entry.get("author", "")),
        abstract=ARXIV_PREAMBLE.sub("", clean(entry.get("summary", ""))),
        categories=[t.term for t in entry.get("tags", [])],
        link=entry.get("link", ""),
        published_at=published_at(entry),
    )


PARSERS = {"arxiv": parse_arxiv}


def parse_feed(kind: str, content: bytes) -> list[PaperEntry]:
    """Parse a feed into paper entries. Entries without an identifier are skipped."""
    if kind not in PARSERS:
        raise FeedError(f"unknown kind '{kind}'")
    parsed = feedparser.parse(content)
    if parsed.bozo and not parsed.entries:
        raise FeedError(f"unreadable feed: {parsed.get('bozo_exception')}")
    entries = (PARSERS[kind](entry, parsed.feed) for entry in parsed.entries)
    return [e for e in entries if e is not None]
