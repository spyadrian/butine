from alembic import command
from sqlalchemy import text

from tests.conftest import alembic_config


def test_models_match_migrations(engine):
    """Fails if a model changed without a new migration (alembic revision --autogenerate)."""
    command.check(alembic_config())


def test_migrations_go_down_and_up_again(engine):
    command.downgrade(alembic_config(), "base")
    command.upgrade(alembic_config(), "head")


def test_a_paper_received_by_rss_gets_its_first_category_as_primary(engine):
    command.downgrade(alembic_config(), "3d8a6f2c5e17")
    try:
        with engine.begin() as conn:
            source = conn.scalar(
                text(
                    "INSERT INTO sources (slug, name, query, kind, active, consecutive_failures) "
                    "VALUES ('cs', 'CS', 'cat:cs.*', 'arxiv', true, 0) RETURNING id"
                )
            )
            for number, categories in (("1", "{cs.AR,cs.LG}"), ("2", "{}")):
                conn.execute(
                    text(
                        "INSERT INTO papers (external_id, source_id, title, authors, abstract, "
                        "categories, link) VALUES (:id, :source, 'T', '{}', 'A', :cats, 'l')"
                    ),
                    {"id": f"arxiv:2610.{number}", "source": source, "cats": categories},
                )

        command.upgrade(alembic_config(), "head")

        with engine.connect() as conn:
            rows = conn.execute(
                text("SELECT primary_category FROM papers ORDER BY external_id")
            ).scalars()
            assert list(rows) == ["cs.AR", ""]
    finally:
        command.upgrade(alembic_config(), "head")
        with engine.begin() as conn:
            conn.execute(text("DELETE FROM papers; DELETE FROM sources"))
