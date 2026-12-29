"""Command-line interface for the DBMS Voting System Management System."""

from __future__ import annotations

import argparse
from pathlib import Path
from typing import Sequence

from src.db import DEFAULT_DB_PATH, init_db, seed_demo_data
from src.reports import export_results_csv, format_results_table
from src.voting_service import VotingError, VotingService


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="voting-cli",
        description="DBMS Voting System Management System (SQLite 3 + 3NF Schema + Triggers + Views)",
    )
    parser.add_argument(
        "--db",
        default=str(DEFAULT_DB_PATH),
        help=f"Path to SQLite database file (default: {DEFAULT_DB_PATH})",
    )
    sub = parser.add_subparsers(dest="command", required=True)

    sub.add_parser("init", help="Initialize tables, constraints, indexes, triggers, and views.")
    sub.add_parser("seed", help="Initialize and seed sample student council election data.")
    sub.add_parser("elections", help="List all elections.")

    res = sub.add_parser("results", help="Show election results from v_election_results.")
    res.add_argument("--election-id", type=int, default=None)

    trn = sub.add_parser("turnout", help="Show voter turnout from v_voter_turnout.")
    trn.add_argument("--election-id", type=int, default=None)

    win = sub.add_parser("winners", help="Show leading/winning candidates (handles ties).")
    win.add_argument("--election-id", type=int, default=None)

    aud = sub.add_parser("audit", help="Show recent immutable audit log events.")
    aud.add_argument("--limit", type=int, default=20)

    exp = sub.add_parser("export-csv", help="Export election results to a CSV file.")
    exp.add_argument("--out", default="exports/election_results.csv")
    exp.add_argument("--election-id", type=int, default=None)

    reg = sub.add_parser("register-voter", help="Register a new voter (password hashed with PBKDF2).")
    reg.add_argument("--student-code", required=True)
    reg.add_argument("--name", required=True)
    reg.add_argument("--email", required=True)
    reg.add_argument("--department", required=True)
    reg.add_argument("--password", required=True)
    reg.add_argument("--verified", action="store_true")

    ver = sub.add_parser("verify-voter", help="Verify or unverify a voter by ID.")
    ver.add_argument("--voter-id", type=int, required=True)
    ver.add_argument("--unverify", action="store_true")

    vote = sub.add_parser("vote", help="Cast an atomic ballot (enforces active election & no double voting).")
    vote.add_argument("--election-id", type=int, required=True)
    vote.add_argument("--position-id", type=int, required=True)
    vote.add_argument("--candidate-id", type=int, required=True)
    vote.add_argument("--voter-id", type=int, required=True)

    return parser


def main(argv: Sequence[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    db_path = Path(args.db)
    svc = VotingService(db_path)

    try:
        if args.command == "init":
            init_db(db_path)
            print(f"Initialized database schema at {db_path}")
        elif args.command == "seed":
            seed_demo_data(db_path)
            print(f"Seeded sample student council election at {db_path}")
        elif args.command == "elections":
            for e in svc.list_elections():
                print(f"[{e['election_id']}] {e['title']} ({e['status']}) {e['starts_at']} -> {e['ends_at']}")
        elif args.command == "results":
            print(format_results_table(svc.get_results(args.election_id)))
        elif args.command == "turnout":
            for t in svc.get_turnout(args.election_id):
                print(
                    f"[{t['election_id']}] {t['election_title']}: "
                    f"{t['voters_participated']}/{t['verified_voters']} ({t['turnout_pct']:.2f}%)"
                )
        elif args.command == "winners":
            rows = svc.get_winners(args.election_id)
            if not rows:
                print("No ballots recorded yet.")
            for w in rows:
                print(
                    f"{w['position_title']}: {w['candidate_name']} "
                    f"({w['vote_count']} votes, {w['vote_share_pct']:.2f}%)"
                )
        elif args.command == "audit":
            for a in svc.get_audit_logs(args.limit):
                print(f"[{a['created_at']}] {a['event_type']} | {a['actor']} | {a['details']}")
        elif args.command == "export-csv":
            rows = svc.get_results(args.election_id)
            saved = export_results_csv(rows, args.out)
            print(f"Exported {len(rows)} rows to {saved}")
        elif args.command == "register-voter":
            vid = svc.register_voter(
                args.student_code,
                args.name,
                args.email,
                args.department,
                args.password,
                is_verified=args.verified,
            )
            print(f"Registered voter #{vid} ({args.student_code})")
        elif args.command == "verify-voter":
            svc.set_voter_verified(args.voter_id, verified=not args.unverify)
            state = "unverified" if args.unverify else "verified"
            print(f"Voter #{args.voter_id} marked {state}.")
        elif args.command == "vote":
            bid = svc.cast_ballot(args.election_id, args.position_id, args.candidate_id, args.voter_id)
            print(f"Recorded ballot #{bid} successfully.")
    except (VotingError, ValueError) as exc:
        print(f"ERROR: {exc}")
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
