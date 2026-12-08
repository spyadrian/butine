"""read top picks

Revision ID: 5e2c8b1d9f04
Revises: 8d3f1a6b2c47
Create Date: 2026-12-08 23:00:00.000000

"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import postgresql

# revision identifiers, used by Alembic.
revision: str = "5e2c8b1d9f04"
down_revision: str | Sequence[str] | None = "8d3f1a6b2c47"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    """Upgrade schema."""
    # NULL: the top picks recorded before this get read through the worker's queue.
    op.add_column(
        "papers", sa.Column("top_pick_read_at", sa.DateTime(timezone=True), nullable=True)
    )
    op.add_column(
        "papers",
        sa.Column("key_figures", postgresql.JSONB(astext_type=sa.Text()), nullable=True),
    )
    op.add_column("papers", sa.Column("has_code", sa.Boolean(), nullable=True))


def downgrade() -> None:
    """Downgrade schema."""
    op.drop_column("papers", "has_code")
    op.drop_column("papers", "key_figures")
    op.drop_column("papers", "top_pick_read_at")
