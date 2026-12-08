import json
import logging
import time

import httpx2
from fastembed import TextEmbedding
from sqlalchemy.orm import Session

from app.config import EMBEDDING_MODEL
from app.db import SessionLocal
from app.models import FetchCycle
from app.services.cycle import run_cycle
from app.services.embeddings import Embed

CYCLE_PAUSE_SECONDS = 60


def run_once(session: Session, client: httpx2.Client, embed: Embed) -> None:
    """Run one cycle and log its record as one JSON line on stdout (the numbers of /v1/stats)."""
    cycle = run_cycle(session, client, embed)
    log = {c.key: getattr(cycle, c.key) for c in FetchCycle.__table__.columns if c.key != "id"}
    print(json.dumps(log | {"started_at": cycle.started_at.isoformat()}), flush=True)


def main() -> None:
    logging.basicConfig(level=logging.INFO)
    model = TextEmbedding(EMBEDDING_MODEL)  # loaded once; the worker peaks ~570 MB on 2,000 papers

    def embed(texts: list[str]):
        # 8k-token context: big batches of long abstracts blow up the RAM
        return model.embed(texts, batch_size=2)

    with httpx2.Client(
        timeout=30, follow_redirects=True, headers={"User-Agent": "butine/0.1"}
    ) as client:
        while True:
            try:
                with SessionLocal() as session:
                    run_once(session, client, embed)
            except Exception:
                # Keep the worker alive (e.g. tables not migrated yet, a feed down).
                logging.exception("fetch cycle failed")
            time.sleep(CYCLE_PAUSE_SECONDS)


if __name__ == "__main__":
    main()
