"""add top picks read to fetch cycles

Revision ID: 9e7c2b5a1d36
Revises: 6a1d4e8b3f52
Create Date: 2026-12-09 11:00:00.000000

"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

# revision identifiers, used by Alembic.
revision: str = "9e7c2b5a1d36"
down_revision: str | Sequence[str] | None = "6a1d4e8b3f52"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    """Upgrade schema."""
    # Past cycles get 0, then the default goes so the worker must always set it.
    op.add_column(
        "fetch_cycles",
        sa.Column("top_picks_read", sa.Integer(), nullable=False, server_default="0"),
    )
    op.alter_column("fetch_cycles", "top_picks_read", server_default=None)


def downgrade() -> None:
    """Downgrade schema."""
    op.drop_column("fetch_cycles", "top_picks_read")
