"""create matches

Revision ID: 5e3a9c1b7d20
Revises: 7b1e4d2a9c3f
Create Date: 2026-12-08 12:00:00.000000

"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

from app.config import MATCH_THRESHOLD

# revision identifiers, used by Alembic.
revision: str = "5e3a9c1b7d20"
down_revision: str | Sequence[str] | None = "7b1e4d2a9c3f"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    """Upgrade schema."""
    op.create_table(
        "matches",
        sa.Column("drawer_id", sa.Integer(), nullable=False),
        sa.Column("paper_id", sa.Integer(), nullable=False),
        sa.Column("score", sa.Float(), nullable=False),
        sa.ForeignKeyConstraint(["drawer_id"], ["drawers.id"], ondelete="CASCADE"),
        sa.ForeignKeyConstraint(["paper_id"], ["papers.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("drawer_id", "paper_id"),
    )
    op.create_index(op.f("ix_matches_paper_id"), "matches", ["paper_id"], unique=False)
    # The papers and drawers embedded so far: the worker only records new ones.
    op.execute(
        sa.text(
            """
            INSERT INTO matches (drawer_id, paper_id, score)
            SELECT d.id, p.id, 1 - (p.embedding <=> d.embedding)
            FROM papers p CROSS JOIN drawers d
            WHERE 1 - (p.embedding <=> d.embedding) >= :threshold
            """
        ).bindparams(threshold=MATCH_THRESHOLD)
    )


def downgrade() -> None:
    """Downgrade schema."""
    op.drop_index(op.f("ix_matches_paper_id"), table_name="matches")
    op.drop_table("matches")
