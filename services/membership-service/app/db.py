"""PostgreSQL connection pool and schema setup."""
import logging
import os
import time
from pathlib import Path

from psycopg.rows import dict_row
from psycopg_pool import ConnectionPool

log = logging.getLogger(__name__)

DATABASE_URL = os.getenv("DATABASE_URL", "postgresql://localhost:5432/postgres")

# The pool reconnects by itself if PostgreSQL restarts:
# check_connection tests each connection before handing it out.
pool = ConnectionPool(
    DATABASE_URL,
    min_size=1,
    max_size=5,
    open=False,
    kwargs={"row_factory": dict_row},
    check=ConnectionPool.check_connection,
)


def init_db(retries: int = 30, delay: float = 2.0):
    """Open the pool and create tables. Waits for the database on startup."""
    pool.open(wait=False)
    schema = (Path(__file__).parent / "schema.sql").read_text()
    for attempt in range(1, retries + 1):
        try:
            with pool.connection() as conn:
                conn.execute(schema)
            log.info("database ready")
            return
        except Exception as exc:  # database not up yet
            log.warning(f"database not ready (attempt {attempt}/{retries}): {exc}")
            time.sleep(delay)
    raise RuntimeError("database not reachable, giving up")


def db_ok() -> bool:
    try:
        with pool.connection(timeout=2) as conn:
            conn.execute("SELECT 1")
        return True
    except Exception:
        return False
