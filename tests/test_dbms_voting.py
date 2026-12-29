"""Comprehensive pytest suite verifying DBMS constraints, triggers, views, ACID safety, CLI & exports."""

from __future__ import annotations

import csv
import sqlite3
from pathlib import Path

import pytest

from cli import main as cli_main
from src.auth import hash_password, verify_password
from src.db import connect, init_db, seed_demo_data, transaction
from src.reports import export_results_csv, format_results_table
from src.voting_service import VotingError, VotingService


@pytest.fixture()
def db_path(tmp_path: Path) -> Path:
    path = tmp_path / "test_voting.db"
    seed_demo_data(path)
    return path


def test_pbkdf2_password_hashing_is_salted_and_verifies() -> None:
    h1 = hash_password("securePass1")
    h2 = hash_password("securePass1")
    assert h1 != h2
    assert h1.startswith("pbkdf2_sha256$")
    assert verify_password("securePass1", h1)
    assert verify_password("securePass1", h2)
    assert not verify_password("wrongPass", h1)
    assert not verify_password("securePass1", "corrupted-hash")
    with pytest.raises(ValueError):
        hash_password("123")


def test_seed_demo_data_is_idempotent_and_populates_views(db_path: Path) -> None:
    seed_demo_data(db_path)  # re-seeding should not duplicate ballots
    svc = VotingService(db_path)

    results = svc.get_results(election_id=1)
    assert len(results) == 7

    winners = {w["position_title"]: w["candidate_name"] for w in svc.get_winners(election_id=1)}
    assert winners["President"] == "Aisha Rahman"
    assert winners["Vice President"] == "Nadia Karim"
    assert winners["General Secretary"] == "Farhana Akter"

    turnout = svc.get_turnout(election_id=1)[0]
    assert turnout["verified_voters"] == 5
    assert turnout["voters_participated"] == 4
    assert turnout["turnout_pct"] == 80.0


def test_double_voting_is_blocked_by_unique_constraint(db_path: Path) -> None:
    svc = VotingService(db_path)
    voter = svc.authenticate_voter("011221001", "voter123")
    assert voter is not None

    with pytest.raises(VotingError, match="Double vote blocked"):
        svc.cast_ballot(1, 1, 2, voter["voter_id"])


def test_triggers_block_unverified_voter_and_closed_election(db_path: Path) -> None:
    svc = VotingService(db_path)
    unverified = svc.authenticate_voter("011221006", "voter123")
    assert unverified is not None
    assert unverified["is_verified"] == 0

    with pytest.raises(VotingError, match="Voter is not verified"):
        svc.cast_ballot(1, 1, 1, unverified["voter_id"])

    # Verify voter -> trigger logs VOTER_VERIFIED
    svc.set_voter_verified(unverified["voter_id"], True)
    logs = svc.get_audit_logs(10)
    assert any(l["event_type"] == "VOTER_VERIFIED" for l in logs)

    # Create a CLOSED election and verify ballot insert fails via trigger
    closed_id = svc.create_election(
        "Past Election", "Closed test", "2024-01-01 08:00:00", "2024-01-02 18:00:00", status="CLOSED"
    )
    pos_id = svc.add_position(closed_id, "Chair", 1)
    cand_id = svc.add_candidate(pos_id, "Test Candidate", "CSE", "Plan")

    with pytest.raises(VotingError, match="Election is not active"):
        svc.cast_ballot(closed_id, pos_id, cand_id, unverified["voter_id"])

    # Mismatched position/candidate must also be rejected by trigger
    with pytest.raises(VotingError, match="Candidate does not belong"):
        svc.cast_ballot(1, 1, 4, unverified["voter_id"])


def test_atomic_ballot_cast_and_audit_privacy(db_path: Path) -> None:
    svc = VotingService(db_path)
    voter = svc.authenticate_voter("011221005", "voter123")
    assert voter is not None
    assert not svc.voter_has_voted(1, voter["voter_id"])

    svc.cast_ballot(1, 1, 2, voter["voter_id"])
    assert svc.voter_has_voted(1, voter["voter_id"])

    latest = svc.get_audit_logs(1)[0]
    assert latest["event_type"] == "BALLOT_CAST"
    # Audit log must NOT expose candidate name or candidate_id
    assert "Rafiqul" not in latest["details"]
    assert "candidate" not in latest["details"].lower()


def test_sql_injection_resistance_and_fk_cascade(db_path: Path) -> None:
    svc = VotingService(db_path)
    assert svc.authenticate_admin("' OR '1'='1", "anything") is None
    assert svc.authenticate_voter("011221001' OR '1'='1", "anything") is None

    # Test transaction rollback keeps DB clean
    conn = connect(db_path)
    try:
        before = conn.execute("SELECT COUNT(*) FROM elections").fetchone()[0]
        with pytest.raises(sqlite3.IntegrityError):
            with transaction(conn):
                conn.execute(
                    "INSERT INTO elections (title, starts_at, ends_at) VALUES ('Temp', '2026-01-01', '2026-01-02')"
                )
                # Violates CHECK (ends_at > starts_at)
                conn.execute(
                    "INSERT INTO elections (title, starts_at, ends_at) VALUES ('Bad', '2026-05-01', '2026-04-01')"
                )
        after = conn.execute("SELECT COUNT(*) FROM elections").fetchone()[0]
        assert before == after

        # Test ON DELETE CASCADE
        eid = svc.create_election("Cascade Test", "desc", "2026-01-01", "2026-01-02")
        pid = svc.add_position(eid, "Lead")
        svc.add_candidate(pid, "Candidate X")
        conn.execute("DELETE FROM elections WHERE election_id = ?", (eid,))
        assert conn.execute("SELECT COUNT(*) FROM positions WHERE election_id = ?", (eid,)).fetchone()[0] == 0
        assert conn.execute("SELECT COUNT(*) FROM candidates WHERE position_id = ?", (pid,)).fetchone()[0] == 0
    finally:
        conn.close()


def test_winners_view_preserves_ties(tmp_path: Path) -> None:
    path = tmp_path / "tie.db"
    init_db(path)
    svc = VotingService(path)

    eid = svc.create_election("Tie Election", "test", "2026-01-01", "2026-12-31", status="ACTIVE")
    pid = svc.add_position(eid, "Captain")
    c1 = svc.add_candidate(pid, "Alice")
    c2 = svc.add_candidate(pid, "Bob")
    v1 = svc.register_voter("S-001", "V One", "v1@uni.edu", "CSE", "pass123", is_verified=True)
    v2 = svc.register_voter("S-002", "V Two", "v2@uni.edu", "CSE", "pass123", is_verified=True)

    svc.cast_ballot(eid, pid, c1, v1)
    svc.cast_ballot(eid, pid, c2, v2)

    winners = svc.get_winners(eid)
    assert {w["candidate_name"] for w in winners} == {"Alice", "Bob"}
    assert all(w["vote_share_pct"] == 50.0 for w in winners)


def test_csv_export_table_formatting_and_cli(db_path: Path, tmp_path: Path, capsys) -> None:
    svc = VotingService(db_path)
    rows = svc.get_results(1)
    text_table = format_results_table(rows)
    assert "Aisha Rahman" in text_table

    csv_path = tmp_path / "results.csv"
    export_results_csv(rows, csv_path)
    with csv_path.open(encoding="utf-8") as fh:
        exported = list(csv.DictReader(fh))
    assert len(exported) == 7

    rc = cli_main(["--db", str(db_path), "winners", "--election-id", "1"])
    assert rc == 0
    out = capsys.readouterr().out
    assert "Aisha Rahman" in out
