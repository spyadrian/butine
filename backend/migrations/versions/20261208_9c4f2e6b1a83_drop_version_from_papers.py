"""drop version from papers

Revision ID: 9c4f2e6b1a83
Revises: 5b1e7c2a9d40
Create Date: 2026-12-08 10:30:00.000000

"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

# revision identifiers, used by Alembic.
revision: str = "9c4f2e6b1a83"
down_revision: str | Sequence[str] | None = "5b1e7c2a9d40"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    """Upgrade schema."""
    # A paper is read once, at its first submission; its revisions are ignored (ADR 0015).
    op.drop_column("papers", "version")


def downgrade() -> None:
    """Downgrade schema."""
    # The versions are not kept: every paper comes back as version 1.
    op.add_column("papers", sa.Column("version", sa.Integer(), nullable=False, server_default="1"))
    op.alter_column("papers", "version", server_default=None)
