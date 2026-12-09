"""add headlines

Revision ID: 8d3f1a6b2c47
Revises: 7b2e9d4a6c31
Create Date: 2026-12-08 22:00:00.000000

"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

# revision identifiers, used by Alembic.
revision: str = "8d3f1a6b2c47"
down_revision: str | Sequence[str] | None = "7b2e9d4a6c31"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None

CYCLE_COUNTERS = ("headlines_written", "pending_headlines")


def upgrade() -> None:
    """Upgrade schema."""
    # NULL: the matches recorded before this get theirs through the worker's queue.
    op.add_column("papers", sa.Column("headline", sa.Text(), nullable=True))
    for name in CYCLE_COUNTERS:
        # Past cycles get 0, then the default goes so the worker must always set it.
        op.add_column(
            "fetch_cycles", sa.Column(name, sa.Integer(), nullable=False, server_default="0")
        )
        op.alter_column("fetch_cycles", name, server_default=None)


def downgrade() -> None:
    """Downgrade schema."""
    for name in reversed(CYCLE_COUNTERS):
        op.drop_column("fetch_cycles", name)
    op.drop_column("papers", "headline")
