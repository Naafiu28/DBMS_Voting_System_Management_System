-- =====================================================================
-- DBMS Voting System Management System — MySQL 8.0 Schema (3NF / BCNF)
-- Equivalent relational model for XAMPP / MySQL Workbench submissions
-- =====================================================================

CREATE DATABASE IF NOT EXISTS voting_db
    CHARACTER SET utf8mb4
    COLLATE utf8mb4_unicode_ci;

USE voting_db;

CREATE TABLE IF NOT EXISTS admins (
    admin_id       INT AUTO_INCREMENT PRIMARY KEY,
    username       VARCHAR(60) NOT NULL UNIQUE,
    full_name      VARCHAR(120) NOT NULL,
    password_hash  VARCHAR(255) NOT NULL,
    role           ENUM('SUPER_ADMIN', 'ELECTION_OFFICER') NOT NULL DEFAULT 'ELECTION_OFFICER',
    created_at     TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS elections (
    election_id    INT AUTO_INCREMENT PRIMARY KEY,
    title          VARCHAR(160) NOT NULL UNIQUE,
    description    TEXT NOT NULL,
    status         ENUM('DRAFT', 'ACTIVE', 'CLOSED') NOT NULL DEFAULT 'DRAFT',
    starts_at      DATETIME NOT NULL,
    ends_at        DATETIME NOT NULL,
    created_by     INT NULL,
    created_at     TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CHECK (ends_at > starts_at),
    CONSTRAINT fk_elections_admin FOREIGN KEY (created_by) REFERENCES admins(admin_id) ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS positions (
    position_id    INT AUTO_INCREMENT PRIMARY KEY,
    election_id    INT NOT NULL,
    title          VARCHAR(120) NOT NULL,
    display_order  INT NOT NULL DEFAULT 1 CHECK (display_order >= 1),
    UNIQUE KEY uq_position_election_title (election_id, title),
    CONSTRAINT fk_positions_election FOREIGN KEY (election_id) REFERENCES elections(election_id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS voters (
    voter_id       INT AUTO_INCREMENT PRIMARY KEY,
    student_code   VARCHAR(40) NOT NULL UNIQUE,
    full_name      VARCHAR(120) NOT NULL,
    email          VARCHAR(160) NOT NULL UNIQUE,
    department     VARCHAR(80) NOT NULL,
    password_hash  VARCHAR(255) NOT NULL,
    is_verified    TINYINT(1) NOT NULL DEFAULT 0 CHECK (is_verified IN (0, 1)),
    registered_at  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS candidates (
    candidate_id   INT AUTO_INCREMENT PRIMARY KEY,
    position_id    INT NOT NULL,
    full_name      VARCHAR(120) NOT NULL,
    department     VARCHAR(80) NOT NULL DEFAULT 'General',
    manifesto      TEXT NOT NULL,
    UNIQUE KEY uq_candidate_position_name (position_id, full_name),
    CONSTRAINT fk_candidates_position FOREIGN KEY (position_id) REFERENCES positions(position_id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS ballots (
    ballot_id      BIGINT AUTO_INCREMENT PRIMARY KEY,
    election_id    INT NOT NULL,
    position_id    INT NOT NULL,
    candidate_id   INT NOT NULL,
    voter_id       INT NOT NULL,
    cast_at        TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE KEY uq_one_vote_per_position (position_id, voter_id),
    CONSTRAINT fk_ballots_election  FOREIGN KEY (election_id)  REFERENCES elections(election_id)  ON DELETE CASCADE,
    CONSTRAINT fk_ballots_position  FOREIGN KEY (position_id)  REFERENCES positions(position_id)  ON DELETE CASCADE,
    CONSTRAINT fk_ballots_candidate FOREIGN KEY (candidate_id) REFERENCES candidates(candidate_id) ON DELETE CASCADE,
    CONSTRAINT fk_ballots_voter     FOREIGN KEY (voter_id)     REFERENCES voters(voter_id)        ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS audit_logs (
    log_id         BIGINT AUTO_INCREMENT PRIMARY KEY,
    event_type     VARCHAR(40) NOT NULL,
    actor          VARCHAR(80) NOT NULL,
    details        VARCHAR(255) NOT NULL,
    created_at     TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;

CREATE INDEX idx_positions_election  ON positions(election_id);
CREATE INDEX idx_candidates_position ON candidates(position_id);
CREATE INDEX idx_ballots_election    ON ballots(election_id);
CREATE INDEX idx_ballots_candidate   ON ballots(candidate_id);
CREATE INDEX idx_voters_department   ON voters(department);

DELIMITER $$
CREATE TRIGGER trg_ballot_validate_insert
BEFORE INSERT ON ballots
FOR EACH ROW
BEGIN
    DECLARE v_status VARCHAR(20);
    DECLARE v_verified TINYINT(1);
    DECLARE v_pos_election INT;
    DECLARE v_cand_pos INT;

    SELECT status INTO v_status FROM elections WHERE election_id = NEW.election_id;
    IF v_status IS NULL OR v_status <> 'ACTIVE' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Election is not active';
    END IF;

    SELECT is_verified INTO v_verified FROM voters WHERE voter_id = NEW.voter_id;
    IF v_verified IS NULL OR v_verified <> 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Voter is not verified';
    END IF;

    SELECT election_id INTO v_pos_election FROM positions WHERE position_id = NEW.position_id;
    IF v_pos_election IS NULL OR v_pos_election <> NEW.election_id THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Position does not belong to specified election';
    END IF;

    SELECT position_id INTO v_cand_pos FROM candidates WHERE candidate_id = NEW.candidate_id;
    IF v_cand_pos IS NULL OR v_cand_pos <> NEW.position_id THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Candidate does not belong to specified position';
    END IF;
END$$

CREATE TRIGGER trg_ballot_audit_insert
AFTER INSERT ON ballots
FOR EACH ROW
BEGIN
    INSERT INTO audit_logs (event_type, actor, details)
    VALUES (
        'BALLOT_CAST',
        CONCAT('voter#', NEW.voter_id),
        CONCAT('Recorded ballot in election#', NEW.election_id, ', position#', NEW.position_id)
    );
END$$
DELIMITER ;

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
GROUP BY e.election_id, e.title, e.status;
