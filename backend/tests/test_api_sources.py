from app.models import Source


def add_source(session, slug, name, active=True):
    session.add(
        Source(
            slug=slug,
            name=name,
            query=f"cat:{slug}.*",
            kind="arxiv",
            active=active,
            last_submitted_at=None,
            last_error="boom",
        )
    )
    session.flush()


def test_lists_only_active_sources_sorted_by_name(client, session):
    add_source(session, "zeta", "Zeta")
    add_source(session, "alpha", "Alpha")
    add_source(session, "gone", "Gone", active=False)

    response = client.get("/v1/sources")

    assert response.status_code == 200
    assert response.json() == [
        {"slug": "alpha", "name": "Alpha", "query": "cat:alpha.*", "kind": "arxiv"},
        {"slug": "zeta", "name": "Zeta", "query": "cat:zeta.*", "kind": "arxiv"},
    ]
