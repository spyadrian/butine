"""read sources by the arxiv api

Revision ID: 3d8a6f2c5e17
Revises: 9c4f2e6b1a83
Create Date: 2026-12-08 19:00:00.000000

"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

# revision identifiers, used by Alembic.
revision: str = "3d8a6f2c5e17"
down_revision: str | Sequence[str] | None = "9c4f2e6b1a83"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    """Upgrade schema."""
    # A source is read by the arXiv API, not by a feed URL (ADR 0015): an archive with
    # subcategories is queried as "cat:cs.*", one without as "cat:hep-th".
    op.add_column("sources", sa.Column("query", sa.String(length=200), nullable=True))
    op.execute(
        "UPDATE sources SET query = 'cat:' || archive "
        "|| CASE WHEN archive IN ('astro-ph', 'cond-mat', 'cs', 'econ', 'eess', 'math', "
        "'nlin', 'physics', 'q-bio', 'q-fin', 'stat') THEN '.*' ELSE '' END "
        "FROM (SELECT id AS source_id, regexp_replace(url, '^.*/', '') AS archive "
        "FROM sources) AS s WHERE sources.id = s.source_id"
    )
    op.alter_column("sources", "query", nullable=False)
    op.drop_column("sources", "url")
    op.drop_column("sources", "etag")
    op.drop_column("sources", "last_modified")
    op.add_column(
        "sources", sa.Column("last_submitted_at", sa.DateTime(timezone=True), nullable=True)
    )


def downgrade() -> None:
    """Downgrade schema."""
    op.drop_column("sources", "last_submitted_at")
    op.add_column("sources", sa.Column("last_modified", sa.String(length=100), nullable=True))
    op.add_column("sources", sa.Column("etag", sa.String(length=500), nullable=True))
    op.add_column("sources", sa.Column("url", sa.String(length=2000), nullable=True))
    op.execute(
        "UPDATE sources SET url = 'https://rss.arxiv.org/rss/' "
        "|| regexp_replace(query, '^cat:|\\.\\*$', '', 'g')"
    )
    op.alter_column("sources", "url", nullable=False)
    op.drop_column("sources", "query")
