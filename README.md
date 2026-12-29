<p align="center">
  <img src="assets/images/hero-banner.png" alt="BallotGuard — DBMS Voting System Management System" width="100%" />
</p>

<p align="center">
  <img src="assets/badges/mysql.svg" alt="MySQL 8.0" />
  <img src="assets/badges/postgres.svg" alt="PostgreSQL 15+" />
  <img src="assets/badges/sqlite.svg" alt="SQLite 3" />
  <img src="assets/badges/python.svg" alt="Python 3.10+" />
  <img src="assets/badges/tests.svg" alt="pytest 8 passed" />
  <img src="assets/badges/license.svg" alt="MIT License" />
</p>

<p align="center">
  <a href="https://naafiu28.github.io/DBMS_Voting_System_Management_System/"><strong>Live Demo (GitHub Pages) ↗</strong></a> •
  <a href="#features">Features</a> •
  <a href="#er-diagram--3nf-design">ER Diagram</a> •
  <a href="#multi-dbms-support">MySQL / Postgres / SQLite</a> •
  <a href="#quick-start">Quick Start</a> •
  <a href="#testing--ci">Testing &amp; CI</a> •
  <a href="docs/DATABASE_DESIGN.md">Database Design Doc</a>
</p>

---

## Overview

**BallotGuard — Voting System Management System** is a **Database Management Systems (DBMS)** university course project implementing a normalized **3NF/BCNF** election platform across **MySQL 8.0**, **PostgreSQL 15+**, and **SQLite 3** with a Python desktop GUI (**Tkinter**), command-line interface (**CLI**), and automated **pytest** verification.

> **Why Multi-DBMS?** University courses commonly grade against **MySQL / XAMPP** or **PostgreSQL**, while automated grading and offline demos benefit from zero-setup **SQLite 3**. This repository ships feature-equivalent SQL scripts (tables, constraints, indexes, validation triggers, privacy-preserving audit triggers, and reporting views) for all three engines.

---

## Features

| Capability | Implementation |
| :--- | :--- |
| **3NF / BCNF Schema** | 7 normalized tables (`admins`, `elections`, `positions`, `voters`, `candidates`, `ballots`, `audit_logs`) with strict `FOREIGN KEY` cascades and `CHECK` constraints. |
| **Double-Vote Prevention** | Composite `UNIQUE (position_id, voter_id)` constraint enforced directly by the database engine. |
| **Integrity Triggers** | `BEFORE INSERT` trigger blocks voting when the election is not `ACTIVE`, voter is unverified, or position/candidate IDs mismatch. |
| **Privacy-Preserving Audit Trail** | `AFTER INSERT` trigger records `BALLOT_CAST` and `VOTER_VERIFIED` events in `audit_logs` **without** leaking which candidate was chosen. |
| **Dynamic Reporting Views** | `v_election_results` (counts & share %), `v_voter_turnout` (participation %), and `v_position_winners` (preserves ties). |
| **ACID Transactions & Security** | `BEGIN IMMEDIATE` / `COMMIT` / `ROLLBACK`, 100% parameterized queries (SQL-injection safe), and salted **PBKDF2-HMAC-SHA256** password hashing. |
| **Desktop GUI + CLI + CSV Export** | Tabbed Tkinter app (`gui.py`), `argparse` CLI (`cli.py`), and UTF-8 CSV results export (`src/reports.py`). |

---

## ER Diagram & 3NF Design

<p align="center">
  <img src="assets/images/er-diagram.png" alt="Normalized 3NF/BCNF ER Diagram" width="100%" />
</p>

See [`docs/DATABASE_DESIGN.md`](docs/DATABASE_DESIGN.md) for the full Mermaid ER diagram, functional dependency analysis, and 1NF → 2NF → 3NF → BCNF normalization proof.

---

## Multi-DBMS Support

| Database Engine | Schema File | Setup Command |
| :--- | :--- | :--- |
| **MySQL 8.0 / MariaDB** | [`sql/schema_mysql.sql`](sql/schema_mysql.sql) | `mysql -u root -p < sql/schema_mysql.sql` |
| **PostgreSQL 15+** | [`sql/schema_postgresql.sql`](sql/schema_postgresql.sql) | `psql -d voting_db -f sql/schema_postgresql.sql` |
| **SQLite 3** *(default runtime)* | [`sql/schema_sqlite.sql`](sql/schema_sqlite.sql) | `python cli.py seed` |

See [`.env.example`](.env.example) for environment variable configuration across backends.

---

## Demo Credentials (Offline Seeded Database)

| Role | Identifier | Password | Notes |
| :--- | :--- | :--- | :--- |
| **Admin** | `admin` | `admin123` | Unlocks voter verification in Admin Console |
| **Voter (Unvoted & Verified)** | `011221005` | `voter123` | Ready to cast fresh votes in all 3 positions |
| **Voter (Already Voted)** | `011221001` | `voter123` | Triggers double-vote `UNIQUE` block demo |
| **Voter (Unverified)** | `011221006` | `voter123` | Triggers `BEFORE INSERT` unverified block demo |

---

## Quick Start

### 1. Run via CLI
```bash
git clone https://github.com/Naafiu28/DBMS-Voting-System-Management-System.git
cd DBMS-Voting-System-Management-System

python cli.py seed
python cli.py results
python cli.py turnout
python cli.py winners
python cli.py audit --limit 10
python cli.py export-csv --out exports/election_results.csv
```

### 2. Launch the Desktop GUI
```bash
python gui.py
```

### 3. Run Automated Tests
```bash
python -m pytest tests -v
```

---

## Testing & CI

Verified locally on Python 3.14 (`8 passed in 2.90s`) and automated via [`.github/workflows/ci.yml`](.github/workflows/ci.yml):
- Salted PBKDF2 hashing & constant-time verification
- Idempotent demo seeding & SQL reporting views
- `UNIQUE (position_id, voter_id)` double-vote blocking
- `BEFORE INSERT` trigger blocking unverified voters, closed elections & mismatched foreign keys
- Atomic transaction rollback & `ON DELETE CASCADE` integrity
- Audit-log privacy (no candidate identity leaked)
- SQL-injection resistance
- Tie-preserving winners view, CSV export & CLI smoke test

---

## Project Structure

```text
DBMS-Voting-System-Management-System/
├── sql/
│   ├── schema_mysql.sql         # MySQL 8.0 / InnoDB schema, triggers & views
│   ├── schema_postgresql.sql    # PostgreSQL 15+ schema, PL/pgSQL triggers & views
│   ├── schema_sqlite.sql        # SQLite 3 schema, triggers, indexes & views
│   └── seed_sample.sql          # Sample student council election metadata
├── src/
│   ├── auth.py                  # Salted PBKDF2-HMAC-SHA256 hashing & verification
│   ├── db.py                    # SQLite connection manager, init, seed & ACID txn helper
│   ├── voting_service.py        # Parameterized CRUD, ballot casting & view queries
│   └── reports.py               # CSV export & aligned ASCII tally formatter
├── cli.py                       # Argparse CLI (init/seed/results/turnout/winners/audit/vote)
├── gui.py                       # Tabbed Tkinter desktop portal (Voter/Results/Admin/Audit)
├── tests/test_dbms_voting.py    # 8 pytest tests verifying DBMS invariants
├── docs/DATABASE_DESIGN.md      # Mermaid ER diagram & 3NF/BCNF normalization proof
├── assets/                      # Hero banner, ER diagram PNG & SVG badges
└── .github/                     # CI workflow, issue templates & PR template
```

## License

Released under the [MIT License](LICENSE).
