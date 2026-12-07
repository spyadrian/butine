"""rename prompts to drawers

Revision ID: 7b1e4d2a9c3f
Revises: 2343117945c5
Create Date: 2026-12-07 18:00:00.000000

"""

from collections.abc import Sequence

from alembic import op

# revision identifiers, used by Alembic.
revision: str = "7b1e4d2a9c3f"
down_revision: str | Sequence[str] | None = "2343117945c5"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None

# A drawer holds a name, an icon and a prompt (GLOSSARY.md); the prompt is its text.
RENAMES = [
    "ALTER TABLE {old} RENAME TO {new}",
    "ALTER TABLE {new} RENAME COLUMN {old_text} TO {new_text}",
    "ALTER TABLE {new} RENAME CONSTRAINT {old}_pkey TO {new}_pkey",
    "ALTER TABLE {new} RENAME CONSTRAINT {old}_user_id_fkey TO {new}_user_id_fkey",
    "ALTER SEQUENCE {old}_id_seq RENAME TO {new}_id_seq",
]


def _rename(old: str, new: str, old_text: str, new_text: str) -> None:
    for statement in RENAMES:
        op.execute(statement.format(old=old, new=new, old_text=old_text, new_text=new_text))


def upgrade() -> None:
    """Upgrade schema."""
    _rename("prompts", "drawers", "text", "prompt")


def downgrade() -> None:
    """Downgrade schema."""
    _rename("drawers", "prompts", "prompt", "text")
