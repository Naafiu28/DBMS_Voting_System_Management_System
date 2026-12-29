"""Parameterized DBMS service layer for elections, voters, ballots, and SQL-view reporting."""

from __future__ import annotations

import sqlite3
from pathlib import Path
from typing import Any

from src.auth import hash_password, verify_password
from src.db import DEFAULT_DB_PATH, connect, transaction


class VotingError(Exception):
    """Domain error raised for invalid voting operations or constraint violations."""


class VotingService:
    """High-level API over SQLite 3 enforcing ACID semantics and parameterized queries."""

    def __init__(self, db_path: Path | str = DEFAULT_DB_PATH) -> None:
        self.db_path = Path(db_path)

    def _conn(self) -> sqlite3.Connection:
        return connect(self.db_path)

    # ------------------------------------------------------------------
    # Authentication
    # ------------------------------------------------------------------
    def authenticate_admin(self, username: str, password: str) -> dict[str, Any] | None:
        with self._conn() as conn:
            row = conn.execute(
                "SELECT admin_id, username, full_name, password_hash, role FROM admins WHERE username = ?",
                (username.strip(),),
            ).fetchone()
        if not row or not verify_password(password, row["password_hash"]):
            return None
        return {k: row[k] for k in ("admin_id", "username", "full_name", "role")}

    def authenticate_voter(self, student_code: str, password: str) -> dict[str, Any] | None:
        with self._conn() as conn:
            row = conn.execute(
                """
                SELECT voter_id, student_code, full_name, email, department, password_hash, is_verified
                FROM voters WHERE student_code = ?
                """,
                (student_code.strip(),),
            ).fetchone()
        if not row or not verify_password(password, row["password_hash"]):
            return None
        return {
            k: row[k]
            for k in ("voter_id", "student_code", "full_name", "email", "department", "is_verified")
        }

    # ------------------------------------------------------------------
    # Elections, Positions & Candidates
    # ------------------------------------------------------------------
    def list_elections(self) -> list[dict[str, Any]]:
        with self._conn() as conn:
            rows = conn.execute(
                "SELECT election_id, title, description, status, starts_at, ends_at FROM elections ORDER BY election_id"
            ).fetchall()
        return [dict(r) for r in rows]

    def create_election(
        self, title: str, description: str, starts_at: str, ends_at: str, status: str = "DRAFT"
    ) -> int:
        try:
            with self._conn() as conn:
                with transaction(conn):
                    cur = conn.execute(
                        """
                        INSERT INTO elections (title, description, status, starts_at, ends_at)
                        VALUES (?, ?, ?, ?, ?)
                        """,
                        (title.strip(), description.strip(), status.strip().upper(), starts_at, ends_at),
                    )
                    conn.execute(
                        "INSERT INTO audit_logs (event_type, actor, details) VALUES (?, ?, ?)",
                        ("ELECTION_CREATED", "admin", f"Created election '{title.strip()}'"),
                    )
                    return int(cur.lastrowid)
        except sqlite3.IntegrityError as exc:
            raise VotingError(f"Could not create election: {exc}") from exc

    def set_election_status(self, election_id: int, status: str) -> None:
        status_norm = status.strip().upper()
        try:
            with self._conn() as conn:
                with transaction(conn):
                    cur = conn.execute(
                        "UPDATE elections SET status = ? WHERE election_id = ?",
                        (status_norm, election_id),
                    )
                    if cur.rowcount == 0:
                        raise VotingError(f"Election #{election_id} not found.")
                    conn.execute(
                        "INSERT INTO audit_logs (event_type, actor, details) VALUES (?, ?, ?)",
                        ("ELECTION_STATUS", "admin", f"Election#{election_id} set to {status_norm}"),
                    )
        except sqlite3.IntegrityError as exc:
            raise VotingError(f"Invalid election status: {exc}") from exc

    def add_position(self, election_id: int, title: str, display_order: int = 1) -> int:
        try:
            with self._conn() as conn:
                with transaction(conn):
                    cur = conn.execute(
                        "INSERT INTO positions (election_id, title, display_order) VALUES (?, ?, ?)",
                        (election_id, title.strip(), display_order),
                    )
                    return int(cur.lastrowid)
        except sqlite3.IntegrityError as exc:
            raise VotingError(f"Could not add position: {exc}") from exc

    def list_positions(self, election_id: int) -> list[dict[str, Any]]:
        with self._conn() as conn:
            rows = conn.execute(
                """
                SELECT position_id, election_id, title, display_order
                FROM positions WHERE election_id = ? ORDER BY display_order, position_id
                """,
                (election_id,),
            ).fetchall()
        return [dict(r) for r in rows]

    def add_candidate(
        self, position_id: int, full_name: str, department: str = "General", manifesto: str = ""
    ) -> int:
        try:
            with self._conn() as conn:
                with transaction(conn):
                    cur = conn.execute(
                        """
                        INSERT INTO candidates (position_id, full_name, department, manifesto)
                        VALUES (?, ?, ?, ?)
                        """,
                        (position_id, full_name.strip(), department.strip(), manifesto.strip()),
                    )
                    return int(cur.lastrowid)
        except sqlite3.IntegrityError as exc:
            raise VotingError(f"Could not add candidate: {exc}") from exc

    def list_candidates(self, position_id: int) -> list[dict[str, Any]]:
        with self._conn() as conn:
            rows = conn.execute(
                """
                SELECT candidate_id, position_id, full_name, department, manifesto
                FROM candidates WHERE position_id = ? ORDER BY full_name
                """,
                (position_id,),
            ).fetchall()
        return [dict(r) for r in rows]

    # ------------------------------------------------------------------
    # Voters
    # ------------------------------------------------------------------
    def register_voter(
        self,
        student_code: str,
        full_name: str,
        email: str,
        department: str,
        password: str,
        is_verified: bool = False,
    ) -> int:
        pw_hash = hash_password(password)
        try:
            with self._conn() as conn:
                with transaction(conn):
                    cur = conn.execute(
                        """
                        INSERT INTO voters (student_code, full_name, email, department, password_hash, is_verified)
                        VALUES (?, ?, ?, ?, ?, ?)
                        """,
                        (
                            student_code.strip(),
                            full_name.strip(),
                            email.strip().lower(),
                            department.strip(),
                            pw_hash,
                            1 if is_verified else 0,
                        ),
                    )
                    conn.execute(
                        "INSERT INTO audit_logs (event_type, actor, details) VALUES (?, ?, ?)",
                        ("VOTER_REGISTERED", student_code.strip(), f"Registered voter in {department.strip()}"),
                    )
                    return int(cur.lastrowid)
        except sqlite3.IntegrityError as exc:
            raise VotingError(f"Could not register voter: {exc}") from exc

    def set_voter_verified(self, voter_id: int, verified: bool) -> None:
        with self._conn() as conn:
            with transaction(conn):
                cur = conn.execute(
                    "UPDATE voters SET is_verified = ? WHERE voter_id = ?",
                    (1 if verified else 0, voter_id),
                )
                if cur.rowcount == 0:
                    raise VotingError(f"Voter #{voter_id} not found.")

    def list_voters(self) -> list[dict[str, Any]]:
        with self._conn() as conn:
            rows = conn.execute(
                """
                SELECT voter_id, student_code, full_name, email, department, is_verified, registered_at
                FROM voters ORDER BY student_code
                """
            ).fetchall()
        return [dict(r) for r in rows]

    # ------------------------------------------------------------------
    # Ballot Casting (ACID + Trigger + UNIQUE Double-Vote Guard)
    # ------------------------------------------------------------------
    def cast_ballot(
        self, election_id: int, position_id: int, candidate_id: int, voter_id: int
    ) -> int:
        try:
            with self._conn() as conn:
                with transaction(conn):
                    cur = conn.execute(
                        """
                        INSERT INTO ballots (election_id, position_id, candidate_id, voter_id)
                        VALUES (?, ?, ?, ?)
                        """,
                        (election_id, position_id, candidate_id, voter_id),
                    )
                    return int(cur.lastrowid)
        except sqlite3.IntegrityError as exc:
            msg = str(exc)
            if "UNIQUE constraint failed" in msg:
                raise VotingError("Double vote blocked: this voter has already voted for this position.") from exc
            raise VotingError(f"Ballot rejected by database constraint: {msg}") from exc

    def voter_has_voted(self, position_id: int, voter_id: int) -> bool:
        with self._conn() as conn:
            row = conn.execute(
                "SELECT 1 FROM ballots WHERE position_id = ? AND voter_id = ?",
                (position_id, voter_id),
            ).fetchone()
        return row is not None

    # ------------------------------------------------------------------
    # Reporting Views & Audit Logs
    # ------------------------------------------------------------------
    def get_results(self, election_id: int | None = None) -> list[dict[str, Any]]:
        with self._conn() as conn:
            if election_id is not None:
                rows = conn.execute(
                    "SELECT * FROM v_election_results WHERE election_id = ?",
                    (election_id,),
                ).fetchall()
            else:
                rows = conn.execute("SELECT * FROM v_election_results").fetchall()
        return [dict(r) for r in rows]

    def get_turnout(self, election_id: int | None = None) -> list[dict[str, Any]]:
        with self._conn() as conn:
            if election_id is not None:
                rows = conn.execute(
                    "SELECT * FROM v_voter_turnout WHERE election_id = ?",
                    (election_id,),
                ).fetchall()
            else:
                rows = conn.execute("SELECT * FROM v_voter_turnout").fetchall()
        return [dict(r) for r in rows]

    def get_winners(self, election_id: int | None = None) -> list[dict[str, Any]]:
        with self._conn() as conn:
            if election_id is not None:
                rows = conn.execute(
                    "SELECT * FROM v_position_winners WHERE election_id = ?",
                    (election_id,),
                ).fetchall()
            else:
                rows = conn.execute("SELECT * FROM v_position_winners").fetchall()
        return [dict(r) for r in rows]

    def get_audit_logs(self, limit: int = 100) -> list[dict[str, Any]]:
        with self._conn() as conn:
            rows = conn.execute(
                "SELECT log_id, event_type, actor, details, created_at FROM audit_logs ORDER BY log_id DESC LIMIT ?",
                (limit,),
            ).fetchall()
        return [dict(r) for r in rows]
