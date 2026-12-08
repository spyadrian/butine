"""paper primary category, comment and affiliation

Revision ID: 7b2e9d4a6c31
Revises: 3d8a6f2c5e17
Create Date: 2026-12-08 20:00:00.000000

"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

# revision identifiers, used by Alembic.
revision: str = "7b2e9d4a6c31"
down_revision: str | Sequence[str] | None = "3d8a6f2c5e17"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    """Upgrade schema."""
    op.add_column(
        "papers",
        sa.Column("primary_category", sa.String(length=50), server_default="", nullable=False),
    )
    # Received by RSS, a paper was not given its primary category: its first category
    # stands in, or empty when it has none.
    op.execute("UPDATE papers SET primary_category = COALESCE(categories[1], '')")
    op.add_column("papers", sa.Column("comment", sa.Text(), nullable=True))
    op.add_column("papers", sa.Column("affiliation", sa.Text(), nullable=True))


def downgrade() -> None:
    """Downgrade schema."""
    op.drop_column("papers", "affiliation")
    op.drop_column("papers", "comment")
    op.drop_column("papers", "primary_category")
