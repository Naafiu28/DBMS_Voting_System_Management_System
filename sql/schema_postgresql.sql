-- =====================================================================
-- DBMS Voting System Management System — PostgreSQL 15+ Schema (3NF/BCNF)
-- Multi-DBMS edition alongside sql/schema_sqlite.sql & sql/schema_mysql.sql
-- =====================================================================

CREATE TABLE IF NOT EXISTS admins (
    admin_id       SERIAL PRIMARY KEY,
    username       VARCHAR(60) NOT NULL UNIQUE CHECK (length(trim(username)) >= 3),
    full_name      VARCHAR(120) NOT NULL CHECK (length(trim(full_name)) >= 2),
    password_hash  TEXT NOT NULL,
    role           VARCHAR(24) NOT NULL DEFAULT 'ELECTION_OFFICER'
                   CHECK (role IN ('SUPER_ADMIN', 'ELECTION_OFFICER')),
    created_at     TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS elections (
    election_id    SERIAL PRIMARY KEY,
    title          VARCHAR(160) NOT NULL UNIQUE CHECK (length(trim(title)) >= 3),
    description    TEXT NOT NULL DEFAULT '',
    status         VARCHAR(16) NOT NULL DEFAULT 'DRAFT'
                   CHECK (status IN ('DRAFT', 'ACTIVE', 'CLOSED')),
    starts_at      TIMESTAMPTZ NOT NULL,
    ends_at        TIMESTAMPTZ NOT NULL,
    created_by     INTEGER REFERENCES admins(admin_id) ON DELETE SET NULL,
    created_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CHECK (ends_at > starts_at)
);

CREATE TABLE IF NOT EXISTS positions (
    position_id    SERIAL PRIMARY KEY,
    election_id    INTEGER NOT NULL REFERENCES elections(election_id) ON DELETE CASCADE,
    title          VARCHAR(120) NOT NULL CHECK (length(trim(title)) >= 2),
    display_order  INTEGER NOT NULL DEFAULT 1 CHECK (display_order >= 1),
    UNIQUE (election_id, title)
);

CREATE TABLE IF NOT EXISTS voters (
    voter_id       SERIAL PRIMARY KEY,
    student_code   VARCHAR(40) NOT NULL UNIQUE CHECK (length(trim(student_code)) >= 3),
    full_name      VARCHAR(120) NOT NULL CHECK (length(trim(full_name)) >= 2),
    email          VARCHAR(160) NOT NULL UNIQUE CHECK (email LIKE '%@%.%'),
    department     VARCHAR(80) NOT NULL CHECK (length(trim(department)) >= 2),
    password_hash  TEXT NOT NULL,
    is_verified    BOOLEAN NOT NULL DEFAULT FALSE,
    registered_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS candidates (
    candidate_id   SERIAL PRIMARY KEY,
    position_id    INTEGER NOT NULL REFERENCES positions(position_id) ON DELETE CASCADE,
    full_name      VARCHAR(120) NOT NULL CHECK (length(trim(full_name)) >= 2),
    department     VARCHAR(80) NOT NULL DEFAULT 'General',
    manifesto      TEXT NOT NULL DEFAULT '',
    UNIQUE (position_id, full_name)
);

CREATE TABLE IF NOT EXISTS ballots (
    ballot_id      BIGSERIAL PRIMARY KEY,
    election_id    INTEGER NOT NULL REFERENCES elections(election_id) ON DELETE CASCADE,
    position_id    INTEGER NOT NULL REFERENCES positions(position_id) ON DELETE CASCADE,
    candidate_id   INTEGER NOT NULL REFERENCES candidates(candidate_id) ON DELETE CASCADE,
    voter_id       INTEGER NOT NULL REFERENCES voters(voter_id) ON DELETE CASCADE,
    cast_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (position_id, voter_id)
);

CREATE TABLE IF NOT EXISTS audit_logs (
    log_id         BIGSERIAL PRIMARY KEY,
    event_type     VARCHAR(40) NOT NULL,
    actor          VARCHAR(80) NOT NULL,
    details        TEXT NOT NULL,
    created_at     TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_positions_election  ON positions(election_id);
CREATE INDEX IF NOT EXISTS idx_candidates_position ON candidates(position_id);
CREATE INDEX IF NOT EXISTS idx_ballots_election    ON ballots(election_id);
CREATE INDEX IF NOT EXISTS idx_ballots_position    ON ballots(position_id);
CREATE INDEX IF NOT EXISTS idx_ballots_candidate   ON ballots(candidate_id);
CREATE INDEX IF NOT EXISTS idx_voters_department   ON voters(department);

-- PL/pgSQL integrity validation trigger
CREATE OR REPLACE FUNCTION fn_ballot_validate_insert()
RETURNS TRIGGER AS $$
DECLARE
    v_status VARCHAR(16);
    v_verified BOOLEAN;
    v_pos_election INTEGER;
    v_cand_pos INTEGER;
BEGIN
    SELECT status INTO v_status FROM elections WHERE election_id = NEW.election_id;
    IF v_status IS NULL OR v_status <> 'ACTIVE' THEN
        RAISE EXCEPTION 'Election is not active';
    END IF;

    SELECT is_verified INTO v_verified FROM voters WHERE voter_id = NEW.voter_id;
    IF v_verified IS DISTINCT FROM TRUE THEN
        RAISE EXCEPTION 'Voter is not verified';
    END IF;

    SELECT election_id INTO v_pos_election FROM positions WHERE position_id = NEW.position_id;
    IF v_pos_election IS NULL OR v_pos_election <> NEW.election_id THEN
        RAISE EXCEPTION 'Position does not belong to specified election';
    END IF;

    SELECT position_id INTO v_cand_pos FROM candidates WHERE candidate_id = NEW.candidate_id;
    IF v_cand_pos IS NULL OR v_cand_pos <> NEW.position_id THEN
        RAISE EXCEPTION 'Candidate does not belong to specified position';
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_ballot_validate_insert ON ballots;
CREATE TRIGGER trg_ballot_validate_insert
BEFORE INSERT ON ballots
FOR EACH ROW EXECUTE FUNCTION fn_ballot_validate_insert();

-- PL/pgSQL privacy-preserving audit trigger
CREATE OR REPLACE FUNCTION fn_ballot_audit_insert()
RETURNS TRIGGER AS $$
BEGIN
    INSERT INTO audit_logs (event_type, actor, details)
    VALUES (
        'BALLOT_CAST',
        'voter#' || NEW.voter_id,
        'Recorded ballot in election#' || NEW.election_id || ', position#' || NEW.position_id
    );
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_ballot_audit_insert ON ballots;
CREATE TRIGGER trg_ballot_audit_insert
AFTER INSERT ON ballots
FOR EACH ROW EXECUTE FUNCTION fn_ballot_audit_insert();

CREATE OR REPLACE VIEW v_election_results AS
SELECT
    e.election_id,
    e.title AS election_title,
    e.status AS election_status,
    p.position_id,
    p.title AS position_title,
    c.candidate_id,
    c.full_name AS candidate_name,
    c.department AS candidate_department,
    COUNT(b.ballot_id) AS vote_count,
    ROUND(
        CASE
            WHEN (SELECT COUNT(*) FROM ballots bx WHERE bx.position_id = p.position_id) = 0 THEN 0.0
            ELSE (COUNT(b.ballot_id) * 100.0) /
                 (SELECT COUNT(*) FROM ballots bx WHERE bx.position_id = p.position_id)
        END,
        2
    ) AS vote_share_pct
FROM elections e
JOIN positions p  ON p.election_id = e.election_id
JOIN candidates c ON c.position_id = p.position_id
LEFT JOIN ballots b ON b.candidate_id = c.candidate_id
GROUP BY e.election_id, e.title, e.status, p.position_id, p.title, c.candidate_id, c.full_name, c.department;

CREATE OR REPLACE VIEW v_voter_turnout AS
SELECT
    e.election_id,
    e.title AS election_title,
    e.status AS election_status,
    (SELECT COUNT(*) FROM voters WHERE is_verified = TRUE) AS verified_voters,
    COUNT(DISTINCT b.voter_id) AS voters_participated,
    ROUND(
        CASE
            WHEN (SELECT COUNT(*) FROM voters WHERE is_verified = TRUE) = 0 THEN 0.0
            ELSE (COUNT(DISTINCT b.voter_id) * 100.0) /
                 (SELECT COUNT(*) FROM voters WHERE is_verified = TRUE)
        END,
        2
    ) AS turnout_pct
FROM elections e
LEFT JOIN ballots b ON b.election_id = e.election_id
GROUP BY e.election_id, e.title, e.status;
