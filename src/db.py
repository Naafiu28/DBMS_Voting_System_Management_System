"""SQLite 3 connection management, schema initialization, seeding, and ACID transactions."""

from __future__ import annotations

import contextlib
import sqlite3
from pathlib import Path
from typing import Iterator

from src.auth import hash_password

BASE_DIR = Path(__file__).resolve().parent.parent
DEFAULT_DB_PATH = BASE_DIR / "voting_system.db"
SCHEMA_SQLITE_PATH = BASE_DIR / "sql" / "schema_sqlite.sql"
SEED_SAMPLE_PATH = BASE_DIR / "sql" / "seed_sample.sql"


def connect(db_path: Path | str = DEFAULT_DB_PATH) -> sqlite3.Connection:
    """Open a SQLite connection with foreign keys enforced and Row factory enabled."""
    conn = sqlite3.connect(str(db_path), isolation_level=None)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON;")
    conn.execute("PRAGMA busy_timeout = 5000;")
    return conn


@contextlib.contextmanager
def transaction(conn: sqlite3.Connection) -> Iterator[sqlite3.Connection]:
    """Execute a block inside an ACID `BEGIN IMMEDIATE` transaction."""
    conn.execute("BEGIN IMMEDIATE;")
    try:
        yield conn
        conn.execute("COMMIT;")
    except Exception:
        conn.execute("ROLLBACK;")
        raise


def init_db(db_path: Path | str = DEFAULT_DB_PATH) -> None:
    """Create all tables, constraints, indexes, triggers, and views."""
    schema_sql = SCHEMA_SQLITE_PATH.read_text(encoding="utf-8")
    conn = connect(db_path)
    try:
        conn.executescript(schema_sql)
    finally:
        conn.close()


def seed_demo_data(db_path: Path | str = DEFAULT_DB_PATH) -> None:
    """Populate a sample student council election, hashed admin, demo voters, and initial votes."""
    init_db(db_path)
    seed_sql = SEED_SAMPLE_PATH.read_text(encoding="utf-8")
    conn = connect(db_path)
    try:
        conn.executescript(seed_sql)
        with transaction(conn):
            conn.execute(
                """
                INSERT OR IGNORE INTO admins (username, full_name, password_hash, role)
                VALUES (?, ?, ?, 'SUPER_ADMIN')
                """,
                ("admin", "Chief Election Officer", hash_password("admin123")),
            )

            demo_voters = [
                ("011221001", "Sadia Islam",   "sadia@university.edu",   "CSE", "voter123", 1),
                ("011221002", "Imran Hossain", "imran@university.edu",   "EEE", "voter123", 1),
                ("011221003", "Nusrat Jahan",  "nusrat@university.edu",  "BBA", "voter123", 1),
                ("011221004", "Arif Mahmud",   "arif@university.edu",    "CSE", "voter123", 1),
                ("011221005", "Tasnima Akter", "tasnima@university.edu", "CE",  "voter123", 1),
                ("011221006", "Shakib Al Mamun", "shakib@university.edu", "ECO", "voter123", 0),
            ]
            for code, name, email, dept, pw, verified in demo_voters:
                conn.execute(
                    """
                    INSERT OR IGNORE INTO voters
                        (student_code, full_name, email, department, password_hash, is_verified)
                    VALUES (?, ?, ?, ?, ?, ?)
                    """,
                    (code, name, email, dept, hash_password(pw), verified),
                )

            # Seed sample ballots only if election #1 has zero ballots so re-seeding is idempotent
            existing = conn.execute(
                "SELECT COUNT(*) FROM ballots WHERE election_id = 1"
            ).fetchone()[0]
            if existing == 0:
                voter_map = {
                    r["student_code"]: r["voter_id"]
                    for r in conn.execute("SELECT student_code, voter_id FROM voters")
                }
                sample_ballots = [
                    # (student_code, position_id, candidate_id)
                    ("011221001", 1, 1), ("011221001", 2, 4), ("011221001", 3, 6),
                    ("011221002", 1, 2), ("011221002", 2, 4), ("011221002", 3, 7),
                    ("011221003", 1, 1), ("011221003", 2, 5), ("011221003", 3, 6),
                    ("011221004", 1, 1), ("011221004", 2, 4), ("011221004", 3, 6),
                ]
                for code, pos_id, cand_id in sample_ballots:
                    conn.execute(
                        """
                        INSERT INTO ballots (election_id, position_id, candidate_id, voter_id)
                        VALUES (1, ?, ?, ?)
                        """,
                        (pos_id, cand_id, voter_map[code]),
                    )
    finally:
        conn.close()
