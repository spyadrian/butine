"""drop updated_papers from fetch cycles

Revision ID: 5b1e7c2a9d40
Revises: 5e3a9c1b7d20
Create Date: 2026-12-08 10:00:00.000000

"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

# revision identifiers, used by Alembic.
revision: str = "5b1e7c2a9d40"
down_revision: str | Sequence[str] | None = "5e3a9c1b7d20"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    """Upgrade schema."""
    # A known paper is never rewritten (ADR 0015), so no cycle updates any.
    op.drop_column("fetch_cycles", "updated_papers")


def downgrade() -> None:
    """Downgrade schema."""
    # Past cycles get 0, then the default goes so the worker must always set it.
    op.add_column(
        "fetch_cycles",
        sa.Column("updated_papers", sa.Integer(), nullable=False, server_default="0"),
    )
    op.alter_column("fetch_cycles", "updated_papers", server_default=None)
