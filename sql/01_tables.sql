-- BallotGuard 1 of 8: the database and its tables
--
-- Every table holds facts about one thing. Anything that can be worked out
-- (the state of an election, the count, the turnout) is worked out, not stored.
-- All times are in UTC.

SET NAMES utf8mb4 COLLATE utf8mb4_unicode_ci;
SET SESSION sql_mode = 'STRICT_ALL_TABLES,ONLY_FULL_GROUP_BY,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION';

-- This stops on purpose if the database is already there, so that running the
-- installer twice can never wipe an election. To start again, drop it yourself:
--   DROP DATABASE voting_db;
CREATE DATABASE voting_db CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE voting_db;

CREATE TABLE departments (
    dept_code   VARCHAR(8)   NOT NULL,
    name        VARCHAR(80)  NOT NULL,
    PRIMARY KEY (dept_code),
    UNIQUE KEY uq_departments_name (name)
) ENGINE = InnoDB COMMENT = 'Departments of the university';

CREATE TABLE officers (
    officer_id     INT UNSIGNED              NOT NULL AUTO_INCREMENT,
    username       VARCHAR(40)               NOT NULL,
    full_name      VARCHAR(80)               NOT NULL,
    password_hash  VARCHAR(255)              NOT NULL,
    role           ENUM ('CHIEF', 'OFFICER') NOT NULL DEFAULT 'OFFICER',
    PRIMARY KEY (officer_id),
    UNIQUE KEY uq_officers_username (username)
) ENGINE = InnoDB COMMENT = 'People who run elections. Only the chief can publish one';

CREATE TABLE voters (
    voter_id       INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    student_code   CHAR(9)       NOT NULL,
    full_name      VARCHAR(80)   NOT NULL,
    email          VARCHAR(120)  NOT NULL,
    dept_code      VARCHAR(8)    NOT NULL,
    password_hash  VARCHAR(255)  NOT NULL,
    registered_at  DATETIME      NOT NULL DEFAULT '2000-01-01 00:00:00' COMMENT 'Set by a trigger',
    verified_at    DATETIME      NULL                                   COMMENT 'Empty until an officer checks the student',
    PRIMARY KEY (voter_id),
    UNIQUE KEY uq_voters_student_code (student_code),
    UNIQUE KEY uq_voters_email (email),
    KEY ix_voters_department (dept_code),
    CONSTRAINT fk_voters_department FOREIGN KEY (dept_code) REFERENCES departments (dept_code),
    CONSTRAINT ck_voters_student_code CHECK (student_code REGEXP '^[0-9]{9}$'),
    CONSTRAINT ck_voters_email CHECK (email LIKE '_%@_%._%')
) ENGINE = InnoDB COMMENT = 'Everyone who has registered';

CREATE TABLE elections (
    election_id   INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    title         VARCHAR(120)  NOT NULL,
    description   VARCHAR(400)  NOT NULL DEFAULT '',
    opens_at      DATETIME      NOT NULL,
    closes_at     DATETIME      NOT NULL,
    published_at  DATETIME      NULL COMMENT 'Empty while the election is a draft',
    created_by    INT UNSIGNED  NOT NULL,
    PRIMARY KEY (election_id),
    UNIQUE KEY uq_elections_title (title),
    KEY ix_elections_created_by (created_by),
    CONSTRAINT fk_elections_officer FOREIGN KEY (created_by) REFERENCES officers (officer_id),
    CONSTRAINT ck_elections_times CHECK (closes_at > opens_at)
) ENGINE = InnoDB COMMENT = 'Whether one is open is worked out from the clock';

CREATE TABLE positions (
    position_id  INT UNSIGNED      NOT NULL AUTO_INCREMENT,
    election_id  INT UNSIGNED      NOT NULL,
    title        VARCHAR(80)       NOT NULL,
    paper_order  TINYINT UNSIGNED  NOT NULL,
    PRIMARY KEY (position_id),
    UNIQUE KEY uq_positions_title (election_id, title),
    UNIQUE KEY uq_positions_order (election_id, paper_order),
    CONSTRAINT fk_positions_election FOREIGN KEY (election_id) REFERENCES elections (election_id) ON DELETE CASCADE
) ENGINE = InnoDB COMMENT = 'One ballot paper for each position';

CREATE TABLE symbols (
    symbol_code  VARCHAR(16)  NOT NULL,
    name         VARCHAR(40)  NOT NULL,
    PRIMARY KEY (symbol_code),
    UNIQUE KEY uq_symbols_name (name)
) ENGINE = InnoDB COMMENT = 'Pictures a candidate can have on the paper';

CREATE TABLE candidates (
    candidate_id  INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    position_id   INT UNSIGNED  NOT NULL,
    voter_id      INT UNSIGNED  NULL COMMENT 'Empty on the "None of these" line',
    symbol_code   VARCHAR(16)   NOT NULL,
    pledge        VARCHAR(160)  NOT NULL DEFAULT '',
    PRIMARY KEY (candidate_id),
    UNIQUE KEY uq_candidates_voter (position_id, voter_id),
    UNIQUE KEY uq_candidates_symbol (position_id, symbol_code),
    KEY ix_candidates_voter (voter_id),
    KEY ix_candidates_symbol (symbol_code),
    CONSTRAINT fk_candidates_position FOREIGN KEY (position_id) REFERENCES positions (position_id) ON DELETE CASCADE,
    CONSTRAINT fk_candidates_voter FOREIGN KEY (voter_id) REFERENCES voters (voter_id),
    CONSTRAINT fk_candidates_symbol FOREIGN KEY (symbol_code) REFERENCES symbols (symbol_code),
    CONSTRAINT ck_candidates_none CHECK ((voter_id IS NULL AND symbol_code = 'none')
                                      OR (voter_id IS NOT NULL AND symbol_code <> 'none'))
) ENGINE = InnoDB COMMENT = 'The lines on a ballot paper';

-- The secret ballot is these two tables.
--   turnout says WHO has voted, and nothing about their choice.
--   ballots says WHAT was chosen, and nothing about the voter or the time.
-- No column joins one to the other.

CREATE TABLE turnout (
    election_id  INT UNSIGNED  NOT NULL,
    voter_id     INT UNSIGNED  NOT NULL,
    voted_at     DATETIME      NOT NULL DEFAULT '2000-01-01 00:00:00' COMMENT 'Set by a trigger',
    PRIMARY KEY (election_id, voter_id),
    KEY ix_turnout_voter (voter_id),
    CONSTRAINT fk_turnout_election FOREIGN KEY (election_id) REFERENCES elections (election_id),
    CONSTRAINT fk_turnout_voter FOREIGN KEY (voter_id) REFERENCES voters (voter_id)
) ENGINE = InnoDB COMMENT = 'The signed register. The key allows one signature per student';

CREATE TABLE ballots (
    ballot_id     BINARY(16)    NOT NULL COMMENT 'Random, so the order says nothing about time',
    candidate_id  INT UNSIGNED  NOT NULL,
    PRIMARY KEY (ballot_id),
    KEY ix_ballots_candidate (candidate_id),
    CONSTRAINT fk_ballots_candidate FOREIGN KEY (candidate_id) REFERENCES candidates (candidate_id)
) ENGINE = InnoDB COMMENT = 'The papers in the box';

-- Each log entry carries a fingerprint of itself and of the entry before it,
-- so changing or removing an old entry breaks every fingerprint after it.

CREATE TABLE audit_log (
    entry_id     BIGINT UNSIGNED  NOT NULL DEFAULT 0,
    happened_at  DATETIME(6)      NOT NULL DEFAULT '2000-01-01 00:00:00',
    db_account   VARCHAR(160)     NOT NULL DEFAULT '' COMMENT 'The MySQL account that was connected',
    actor        VARCHAR(80)      NOT NULL,
    event        VARCHAR(40)      NOT NULL,
    detail       VARCHAR(255)     NOT NULL,
    prev_hash    BINARY(32)       NOT NULL DEFAULT '',
    entry_hash   BINARY(32)       NOT NULL DEFAULT '',
    PRIMARY KEY (entry_id)
) ENGINE = InnoDB COMMENT = 'What happened, in a chain that shows tampering';

CREATE TABLE audit_head (
    head_id    TINYINT UNSIGNED  NOT NULL,
    last_id    BIGINT UNSIGNED   NOT NULL,
    last_hash  BINARY(32)        NOT NULL,
    PRIMARY KEY (head_id),
    CONSTRAINT ck_audit_head_one_row CHECK (head_id = 1)
) ENGINE = InnoDB COMMENT = 'The end of the chain';

INSERT INTO audit_head (head_id, last_id, last_hash) VALUES (1, 0, UNHEX(REPEAT('00', 32)));

CREATE TABLE login_failures (
    failure_id  BIGINT UNSIGNED  NOT NULL AUTO_INCREMENT,
    account     VARCHAR(60)      NOT NULL,
    failed_at   DATETIME(6)      NOT NULL,
    PRIMARY KEY (failure_id),
    KEY ix_login_failures (account, failed_at)
) ENGINE = InnoDB COMMENT = 'Wrong passwords, to slow down guessing';

-- This table stays empty. MySQL refuses to TRUNCATE or DROP a table that a
-- foreign key points to, so these three keys close a door that triggers can't:
-- TRUNCATE does not fire them.

CREATE TABLE truncate_guard (
    guard_id     TINYINT UNSIGNED  NOT NULL,
    ballot_id    BINARY(16)        NULL,
    election_id  INT UNSIGNED      NULL,
    voter_id     INT UNSIGNED      NULL,
    entry_id     BIGINT UNSIGNED   NULL,
    PRIMARY KEY (guard_id),
    KEY ix_guard_ballot (ballot_id),
    KEY ix_guard_turnout (election_id, voter_id),
    KEY ix_guard_entry (entry_id),
    CONSTRAINT fk_guard_ballot FOREIGN KEY (ballot_id) REFERENCES ballots (ballot_id),
    CONSTRAINT fk_guard_turnout FOREIGN KEY (election_id, voter_id) REFERENCES turnout (election_id, voter_id),
    CONSTRAINT fk_guard_entry FOREIGN KEY (entry_id) REFERENCES audit_log (entry_id),
    CONSTRAINT ck_guard_empty CHECK (guard_id = 0 AND guard_id = 1)
) ENGINE = InnoDB COMMENT = 'Always empty. Stops TRUNCATE on the tables it points to';
