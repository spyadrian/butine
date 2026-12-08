import os

DATABASE_URL = os.environ.get(
    "DATABASE_URL", "postgresql+psycopg://butine:butine@localhost:5432/butine"
)
TEST_DATABASE_URL = os.environ.get(
    "TEST_DATABASE_URL", "postgresql+psycopg://butine:butine@localhost:5432/butine_test"
)
PAPER_RETENTION_DAYS = int(os.environ.get("PAPER_RETENTION_DAYS", "30"))
EMBED_BATCH_LIMIT = int(os.environ.get("EMBED_BATCH_LIMIT", "2000"))  # papers per cycle
MATCH_THRESHOLD = float(os.environ.get("MATCH_THRESHOLD", "0.81"))  # see docs/adr/0006
TOP_PICK_THRESHOLD = float(os.environ.get("TOP_PICK_THRESHOLD", "0.86"))  # see docs/adr/0006
# Changing it means re-embedding everything and a new EMBEDDING_DIM, see docs/adr/0005.
EMBEDDING_MODEL = "ibm-granite/granite-embedding-small-english-r2"
BACKFILL_DAYS = int(os.environ.get("BACKFILL_DAYS", "7"))  # a new drawer also gets recent papers
# Headlines written per worker cycle, to bound a busy day's LLM spend.
HEADLINE_BATCH_LIMIT = int(os.environ.get("HEADLINE_BATCH_LIMIT", "100"))
# Without it the worker skips the LLM steps and the feed shows titles.
ANTHROPIC_API_KEY = os.environ.get("ANTHROPIC_API_KEY") or None
