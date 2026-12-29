# Database Design & Normalization Proof (3NF / BCNF)

**BallotGuard** is designed as a multi-DBMS relational schema with feature-equivalent scripts for:
- **MySQL 8.0 / MariaDB** — [`sql/schema_mysql.sql`](../sql/schema_mysql.sql) (`InnoDB`, `DELIMITER`, `SIGNAL SQLSTATE '45000'`, views)
- **PostgreSQL 15+** — [`sql/schema_postgresql.sql`](../sql/schema_postgresql.sql) (`SERIAL`/`BIGSERIAL`, `TIMESTAMPTZ`, PL/pgSQL triggers, views)
- **SQLite 3** — [`sql/schema_sqlite.sql`](../sql/schema_sqlite.sql) (zero-setup runtime + automated `pytest` CI verification)

---

## Entity-Relationship Diagram

```mermaid
erDiagram
    ADMINS ||--o{ ELECTIONS : "creates (SET NULL)"
    ELECTIONS ||--o{ POSITIONS : "contains (CASCADE)"
    POSITIONS ||--o{ CANDIDATES : "lists (CASCADE)"
    ELECTIONS ||--o{ BALLOTS : "records (CASCADE)"
    POSITIONS ||--o{ BALLOTS : "tracks (CASCADE)"
    CANDIDATES ||--o{ BALLOTS : "receives (CASCADE)"
    VOTERS ||--o{ BALLOTS : "casts (CASCADE)"

    ADMINS {
        int admin_id PK
        varchar username UK
        varchar full_name
        text password_hash
        varchar role
    }
    ELECTIONS {
        int election_id PK
        varchar title UK
        text description
        varchar status
        datetime starts_at
        datetime ends_at
        int created_by FK
    }
    POSITIONS {
        int position_id PK
        int election_id FK
        varchar title
        int display_order
    }
    VOTERS {
        int voter_id PK
        varchar student_code UK
        varchar full_name
        varchar email UK
        varchar department
        text password_hash
        bool is_verified
    }
    CANDIDATES {
        int candidate_id PK
        int position_id FK
        varchar full_name
        varchar department
        text manifesto
    }
    BALLOTS {
        bigint ballot_id PK
        int election_id FK
        int position_id FK
        int candidate_id FK
        int voter_id FK
        datetime cast_at
    }
    AUDIT_LOGS {
        bigint log_id PK
        varchar event_type
        varchar actor
        text details
        datetime created_at
    }
```

---

## Normalization Analysis (1NF → 2NF → 3NF → BCNF)

| Normal Form | How the Schema Satisfies It |
| :--- | :--- |
| **1NF** | Every attribute is atomic (no repeating candidate lists or comma-separated vote IDs inside `elections` or `voters`). |
| **2NF** | All tables use surrogate single-column primary keys (`admin_id`, `election_id`, `position_id`, `voter_id`, `candidate_id`, `ballot_id`, `log_id`), eliminating partial dependencies. |
| **3NF** | No transitive dependencies exist among non-key attributes. Election metadata lives solely in `elections`, position titles in `positions`, voter profiles in `voters`, and tallies are computed dynamically via `v_election_results` instead of stored redundantly. |
| **BCNF** | Every functional dependency determinant is a candidate key (including composite business keys `(election_id, title)`, `(position_id, full_name)`, and `(position_id, voter_id)`). |

---

## Cross-DBMS Feature Comparison

| Feature | MySQL 8.0 (`schema_mysql.sql`) | PostgreSQL 15+ (`schema_postgresql.sql`) | SQLite 3 (`schema_sqlite.sql`) |
| :--- | :--- | :--- | :--- |
| Engine / FK Enforcement | `InnoDB` (native) | Native FKs | `PRAGMA foreign_keys = ON` |
| Double-Vote Prevention | `UNIQUE KEY uq_one_vote_per_position` | `UNIQUE (position_id, voter_id)` | `UNIQUE (position_id, voter_id)` |
| Trigger Validation | `BEFORE INSERT` + `SIGNAL SQLSTATE '45000'` | PL/pgSQL `RAISE EXCEPTION` | `BEFORE INSERT` + `RAISE(ABORT, ...)` |
| Privacy Audit Trigger | `AFTER INSERT` (no candidate recorded) | PL/pgSQL `AFTER INSERT` | `AFTER INSERT` |
| Dynamic Reporting Views | `v_election_results`, `v_voter_turnout` | `v_election_results`, `v_voter_turnout` | `v_election_results`, `v_voter_turnout`, `v_position_winners` |
| Indexes | 5 B-Tree indexes | 6 B-Tree indexes | 6 B-Tree indexes |

---

## Running on MySQL 8.0 or PostgreSQL

### MySQL 8.0 (CLI / XAMPP / Workbench)
```bash
mysql -u root -p < sql/schema_mysql.sql
```

### PostgreSQL 15+ (`psql`)
```bash
createdb voting_db
psql -d voting_db -f sql/schema_postgresql.sql
```

### SQLite 3 (Instant Offline Demo)
```bash
python cli.py seed
python cli.py results
```
