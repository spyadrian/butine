from datetime import UTC, datetime
from pathlib import Path

import pytest

from app.services.arxiv import ArxivError, parse_atom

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
