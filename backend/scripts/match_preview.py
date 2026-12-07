"""Preview prompt ↔ paper matching, to tune MATCH_THRESHOLD.

Scores the papers already embedded by the worker, the way Match does.
Usage: uv run python scripts/match_preview.py prompts.txt [--top 10] [--until YYYY-MM-DD]
prompts.txt holds one English prompt per line. `*` marks a match at the current threshold.
"""

import argparse
import sys
from datetime import date
from pathlib import Path

from fastembed import TextEmbedding
from sqlalchemy import select

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from app.config import EMBEDDING_MODEL, MATCH_THRESHOLD  # noqa: E402
from app.db import SessionLocal  # noqa: E402
from app.models import Paper  # noqa: E402
from app.services.match import normalize, similarity  # noqa: E402


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("prompts", type=Path)
    parser.add_argument("--top", type=int, default=10)
    # the worker keeps adding papers: a fixed cutoff keeps the corpus the same between runs
    parser.add_argument(
        "--until", type=date.fromisoformat, help="only papers fetched before this date (YYYY-MM-DD)"
    )
    args = parser.parse_args()

    prompts = [p.strip() for p in args.prompts.read_text().splitlines() if p.strip()]
    vectors = TextEmbedding(EMBEDDING_MODEL).embed(prompts)
    print(f"MATCH_THRESHOLD={MATCH_THRESHOLD}")
    with SessionLocal() as session:
        for prompt, vector in zip(prompts, vectors, strict=True):
            score = similarity(normalize(vector)).label("score")
            query = select(score, Paper.title, Paper.link).where(Paper.embedding.is_not(None))
            if args.until:
                query = query.where(Paper.fetched_at < args.until)
            print(f"\n=== {prompt}")
            for row in session.execute(query.order_by(score.desc()).limit(args.top)):
                mark = "*" if row.score >= MATCH_THRESHOLD else " "
                print(f"{mark} {row.score:.3f}  {row.title[:100]}  {row.link}")


if __name__ == "__main__":
    main()
