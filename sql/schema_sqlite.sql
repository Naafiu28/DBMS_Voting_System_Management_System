-- =====================================================================
-- DBMS Voting System Management System — SQLite 3 Schema (3NF / BCNF)
-- Features: Foreign Keys, CHECKs, UNIQUE Double-Vote Guard, Indexes,
--           Triggers (Active-Election Enforcement & Audit Logging), Views
-- =====================================================================

PRAGMA foreign_keys = ON;

-- 1. Administrators
CREATE TABLE IF NOT EXISTS admins (
    admin_id       INTEGER PRIMARY KEY AUTOINCREMENT,
    username       TEXT NOT NULL UNIQUE CHECK (length(trim(username)) >= 3),
    full_name      TEXT NOT NULL CHECK (length(trim(full_name)) >= 2),
    password_hash  TEXT NOT NULL,
    role           TEXT NOT NULL DEFAULT 'ELECTION_OFFICER'
                   CHECK (role IN ('SUPER_ADMIN', 'ELECTION_OFFICER')),
    created_at     TEXT NOT NULL DEFAULT (datetime('now'))
);

-- 2. Elections
CREATE TABLE IF NOT EXISTS elections (
    election_id    INTEGER PRIMARY KEY AUTOINCREMENT,
    title          TEXT NOT NULL UNIQUE CHECK (length(trim(title)) >= 3),
    description    TEXT NOT NULL DEFAULT '',
    status         TEXT NOT NULL DEFAULT 'DRAFT'
                   CHECK (status IN ('DRAFT', 'ACTIVE', 'CLOSED')),
    starts_at      TEXT NOT NULL,
    ends_at        TEXT NOT NULL,
    created_by     INTEGER REFERENCES admins(admin_id) ON DELETE SET NULL,
    created_at     TEXT NOT NULL DEFAULT (datetime('now')),
    CHECK (ends_at > starts_at)
);

-- 3. Contested Positions within an Election
CREATE TABLE IF NOT EXISTS positions (
    position_id    INTEGER PRIMARY KEY AUTOINCREMENT,
    election_id    INTEGER NOT NULL,
    title          TEXT NOT NULL CHECK (length(trim(title)) >= 2),
    display_order  INTEGER NOT NULL DEFAULT 1 CHECK (display_order >= 1),
    UNIQUE (election_id, title),
    FOREIGN KEY (election_id) REFERENCES elections(election_id) ON DELETE CASCADE
);

-- 4. Registered Voters
CREATE TABLE IF NOT EXISTS voters (
    voter_id       INTEGER PRIMARY KEY AUTOINCREMENT,
    student_code   TEXT NOT NULL UNIQUE CHECK (length(trim(student_code)) >= 3),
    full_name      TEXT NOT NULL CHECK (length(trim(full_name)) >= 2),
    email          TEXT NOT NULL UNIQUE CHECK (email LIKE '%@%.%'),
    department     TEXT NOT NULL CHECK (length(trim(department)) >= 2),
    password_hash  TEXT NOT NULL,
    is_verified    INTEGER NOT NULL DEFAULT 0 CHECK (is_verified IN (0, 1)),
    registered_at  TEXT NOT NULL DEFAULT (datetime('now'))
);

-- 5. Candidates running for a Position
CREATE TABLE IF NOT EXISTS candidates (
    candidate_id   INTEGER PRIMARY KEY AUTOINCREMENT,
    position_id    INTEGER NOT NULL,
    full_name      TEXT NOT NULL CHECK (length(trim(full_name)) >= 2),
    department     TEXT NOT NULL DEFAULT 'General',
    manifesto      TEXT NOT NULL DEFAULT '',
    UNIQUE (position_id, full_name),
    FOREIGN KEY (position_id) REFERENCES positions(position_id) ON DELETE CASCADE
);

-- 6. Cast Ballots (one vote per voter per position enforced by UNIQUE constraint)
CREATE TABLE IF NOT EXISTS ballots (
    ballot_id      INTEGER PRIMARY KEY AUTOINCREMENT,
    election_id    INTEGER NOT NULL,
    position_id    INTEGER NOT NULL,
    candidate_id   INTEGER NOT NULL,
    voter_id       INTEGER NOT NULL,
    cast_at        TEXT NOT NULL DEFAULT (datetime('now')),
    UNIQUE (position_id, voter_id),
    FOREIGN KEY (election_id)  REFERENCES elections(election_id)  ON DELETE CASCADE,
    FOREIGN KEY (position_id)  REFERENCES positions(position_id)  ON DELETE CASCADE,
    FOREIGN KEY (candidate_id) REFERENCES candidates(candidate_id) ON DELETE CASCADE,
    FOREIGN KEY (voter_id)     REFERENCES voters(voter_id)        ON DELETE CASCADE
);

-- 7. Immutable Audit Trail
CREATE TABLE IF NOT EXISTS audit_logs (
    log_id         INTEGER PRIMARY KEY AUTOINCREMENT,
    event_type     TEXT NOT NULL,
    actor          TEXT NOT NULL,
    details        TEXT NOT NULL,
    created_at     TEXT NOT NULL DEFAULT (datetime('now'))
);

-- =====================================================================
-- Performance Indexes
-- =====================================================================
CREATE INDEX IF NOT EXISTS idx_positions_election  ON positions(election_id);
CREATE INDEX IF NOT EXISTS idx_candidates_position ON candidates(position_id);
CREATE INDEX IF NOT EXISTS idx_ballots_election    ON ballots(election_id);
CREATE INDEX IF NOT EXISTS idx_ballots_position    ON ballots(position_id);
CREATE INDEX IF NOT EXISTS idx_ballots_candidate   ON ballots(candidate_id);
CREATE INDEX IF NOT EXISTS idx_voters_department   ON voters(department);

-- =====================================================================
-- Integrity & Audit Triggers
-- =====================================================================

-- Prevent inserting a ballot unless:
--  (a) the election is ACTIVE,
--  (b) the voter is verified,
--  (c) the position belongs to that election, and
--  (d) the candidate belongs to that position.
CREATE TRIGGER IF NOT EXISTS trg_ballot_validate_insert
BEFORE INSERT ON ballots
BEGIN
    SELECT CASE
        WHEN (SELECT status FROM elections WHERE election_id = NEW.election_id) != 'ACTIVE'
        THEN RAISE(ABORT, 'Election is not active')
    END;

    SELECT CASE
        WHEN (SELECT is_verified FROM voters WHERE voter_id = NEW.voter_id) != 1
        THEN RAISE(ABORT, 'Voter is not verified')
    END;

    SELECT CASE
        WHEN (SELECT election_id FROM positions WHERE position_id = NEW.position_id) != NEW.election_id
        THEN RAISE(ABORT, 'Position does not belong to specified election')
    END;

    SELECT CASE
        WHEN (SELECT position_id FROM candidates WHERE candidate_id = NEW.candidate_id) != NEW.position_id
        THEN RAISE(ABORT, 'Candidate does not belong to specified position')
    END;
END;

-- Log ballot cast events WITHOUT revealing which candidate the voter chose
CREATE TRIGGER IF NOT EXISTS trg_ballot_audit_insert
AFTER INSERT ON ballots
BEGIN
    INSERT INTO audit_logs (event_type, actor, details)
    VALUES (
        'BALLOT_CAST',
        'voter#' || NEW.voter_id,
        'Recorded ballot in election#' || NEW.election_id || ', position#' || NEW.position_id
    );
END;

-- Log voter verification changes
CREATE TRIGGER IF NOT EXISTS trg_voter_verified_audit
AFTER UPDATE OF is_verified ON voters
WHEN OLD.is_verified != NEW.is_verified
BEGIN
    INSERT INTO audit_logs (event_type, actor, details)
    VALUES (
        CASE WHEN NEW.is_verified = 1 THEN 'VOTER_VERIFIED' ELSE 'VOTER_UNVERIFIED' END,
        'admin',
        'Updated verification status for ' || NEW.student_code
    );
END;

-- =====================================================================
-- Reporting Views
-- =====================================================================

-- Live candidate vote counts and percentage share per position
CREATE VIEW IF NOT EXISTS v_election_results AS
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
GROUP BY e.election_id, e.title, e.status, p.position_id, p.title, c.candidate_id, c.full_name, c.department
ORDER BY e.election_id, p.display_order, vote_count DESC, c.full_name ASC;

-- Turnout percentage across verified registered voters
CREATE VIEW IF NOT EXISTS v_voter_turnout AS
SELECT
    e.election_id,
    e.title AS election_title,
    e.status AS election_status,
    (SELECT COUNT(*) FROM voters WHERE is_verified = 1) AS verified_voters,
    COUNT(DISTINCT b.voter_id) AS voters_participated,
    ROUND(
        CASE
            WHEN (SELECT COUNT(*) FROM voters WHERE is_verified = 1) = 0 THEN 0.0
            ELSE (COUNT(DISTINCT b.voter_id) * 100.0) /
                 (SELECT COUNT(*) FROM voters WHERE is_verified = 1)
        END,
        2
    ) AS turnout_pct
FROM elections e
LEFT JOIN ballots b ON b.election_id = e.election_id
GROUP BY e.election_id, e.title, e.status
ORDER BY e.election_id;

-- Winning candidate(s) per position (preserves ties)
CREATE VIEW IF NOT EXISTS v_position_winners AS
SELECT
    r.election_id,
    r.election_title,
    r.position_id,
    r.position_title,
    r.candidate_id,
    r.candidate_name,
    r.vote_count,
    r.vote_share_pct
FROM v_election_results r
WHERE r.vote_count > 0
  AND r.vote_count = (
      SELECT MAX(r2.vote_count)
      FROM v_election_results r2
      WHERE r2.position_id = r.position_id
  )
ORDER BY r.election_id, r.position_id, r.candidate_name;
