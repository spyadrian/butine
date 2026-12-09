"""count answers off format

Revision ID: 6a1d4e8b3f52
Revises: 5e2c8b1d9f04
Create Date: 2026-12-09 10:00:00.000000

"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

# revision identifiers, used by Alembic.
revision: str = "6a1d4e8b3f52"
down_revision: str | Sequence[str] | None = "5e2c8b1d9f04"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None

COUNTERS = ("headline_rejections", "top_pick_rejections")


def upgrade() -> None:
    """Upgrade schema."""
    for name in COUNTERS:
        op.add_column(
            "papers", sa.Column(name, sa.SmallInteger(), nullable=False, server_default="0")
        )


def downgrade() -> None:
    """Downgrade schema."""
    for name in reversed(COUNTERS):
        op.drop_column("papers", name)
