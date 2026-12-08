from alembic import command

from tests.conftest import alembic_config


def test_models_match_migrations(engine):
    """Fails if a model changed without a new migration (alembic revision --autogenerate)."""
    command.check(alembic_config())


def test_migrations_go_down_and_up_again(engine):
    command.downgrade(alembic_config(), "base")
    command.upgrade(alembic_config(), "head")
