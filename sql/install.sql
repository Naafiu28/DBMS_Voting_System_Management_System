-- BallotGuard: the whole database in one file
--
--   mysql -u root -p < sql/install.sql
--   or in phpMyAdmin: Import, choose this file, Go
--
-- Made from the numbered files next to it by tools/join-sql.mjs. Change those.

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


-- BallotGuard 2 of 8: small helpers that the rules use

SET NAMES utf8mb4 COLLATE utf8mb4_unicode_ci;
USE voting_db;

DELIMITER //

-- NOW() and UTC_TIMESTAMP() can be faked: SET timestamp moves both, and
-- SET time_zone moves NOW(). SYSDATE() reads the real clock, and the
-- conversion takes the session's time zone back out.
CREATE FUNCTION utc_now() RETURNS DATETIME(6)
    NOT DETERMINISTIC NO SQL
BEGIN
    RETURN CONVERT_TZ(SYSDATE(6), @@session.time_zone, '+00:00');
END//

-- A 128-bit id that says nothing about when it was made.
CREATE FUNCTION random_id() RETURNS BINARY(16)
    NOT DETERMINISTIC NO SQL
BEGIN
    RETURN UNHEX(LEFT(SHA2(CONCAT(UUID(), '/', RAND(), '/', SYSDATE(6), '/', CONNECTION_ID()), 256), 32));
END//

-- DRAFT, UPCOMING, OPEN or CLOSED. Nobody has to remember to close an election.
CREATE FUNCTION election_state(p_published_at DATETIME, p_opens_at DATETIME, p_closes_at DATETIME)
    RETURNS VARCHAR(9)
    NOT DETERMINISTIC NO SQL
BEGIN
    DECLARE v_now DATETIME(6) DEFAULT utc_now();

    IF p_published_at IS NULL THEN RETURN 'DRAFT'; END IF;
    IF v_now < p_opens_at THEN RETURN 'UPCOMING'; END IF;
    IF v_now < p_closes_at THEN RETURN 'OPEN'; END IF;
    RETURN 'CLOSED';
END//

CREATE FUNCTION is_draft(p_election_id INT UNSIGNED) RETURNS BOOLEAN
    READS SQL DATA
BEGIN
    RETURN EXISTS (SELECT 1 FROM elections WHERE election_id = p_election_id AND published_at IS NULL);
END//

-- The officer a procedure is working for. Someone who types SQL by hand shows
-- up as "no officer", next to the MySQL account they used.
CREATE FUNCTION acting_officer() RETURNS VARCHAR(80)
    READS SQL DATA
BEGIN
    DECLARE v_name VARCHAR(80) DEFAULT 'no officer';
    SELECT username INTO v_name FROM officers WHERE officer_id = @ballotguard_officer;
    RETURN v_name;
END//

-- The fingerprint of one log entry. Hashing each text first keeps the parts
-- apart: ('ab', 'c') and ('a', 'bc') can't give the same result.
CREATE FUNCTION audit_hash(p_prev BINARY(32), p_id BIGINT UNSIGNED, p_at DATETIME(6), p_account VARCHAR(160),
                           p_actor VARCHAR(80), p_event VARCHAR(40), p_detail VARCHAR(255))
    RETURNS BINARY(32)
    DETERMINISTIC NO SQL
BEGIN
    RETURN UNHEX(SHA2(CONCAT(HEX(p_prev), '/', p_id, '/', DATE_FORMAT(p_at, '%Y-%m-%d %H:%i:%s.%f'), '/',
                             SHA2(p_account, 256), SHA2(p_actor, 256), SHA2(p_event, 256), SHA2(p_detail, 256)), 256));
END//

-- Every rule says no in the same way: error 1644, SQLSTATE 45000, plain words.
CREATE PROCEDURE refuse(IN p_message VARCHAR(128))
    NO SQL
BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = p_message;
END//

DELIMITER ;


-- BallotGuard 3 of 8: demo data, and last year's finished election
--
-- This file runs before the rules are switched on. It has to: once they are on,
-- nobody can put a paper into a closed election, and that includes this file.
-- Every person in it is invented.
--
-- For a real election, leave out this file and 07_demo.sql, and add your own
-- departments, symbols and officers.

SET NAMES utf8mb4 COLLATE utf8mb4_unicode_ci;
USE voting_db;

INSERT INTO departments (dept_code, name) VALUES
    ('BBA', 'Business Administration'),
    ('CE',  'Civil Engineering'),
    ('CSE', 'Computer Science and Engineering'),
    ('ECO', 'Economics'),
    ('EEE', 'Electrical and Electronic Engineering');

-- Things students carry. None of them is the symbol of a political party.
INSERT INTO symbols (symbol_code, name) VALUES
    ('none',       'None of these'),
    ('backpack',   'Backpack'),
    ('bell',       'Bell'),
    ('bulb',       'Light bulb'),
    ('camera',     'Camera'),
    ('cup',        'Teacup'),
    ('glasses',    'Glasses'),
    ('headphones', 'Headphones'),
    ('key',        'Key'),
    ('pencil',     'Pencil'),
    ('plane',      'Paper plane');

-- The passwords are bcrypt hashes. They stand for admin123 and officer123.
INSERT INTO officers (officer_id, username, full_name, password_hash, role) VALUES
    (1, 'admin',   'Chief Election Officer', '$2y$10$3SiVoG0By084l0Bahq2lPOYaD4/KqPnaclrvpwtMExp1Io6blZ9Q.', 'CHIEF'),
    (2, 'officer', 'Polling Officer',        '$2y$10$fFSXXBrZaMA5yjN2anPNT.70iAno9PIWZyQC6FtGlMjI05rQh6S/2', 'OFFICER');

-- 72 students. Everyone's password is voter123.
INSERT INTO voters (voter_id, student_code, full_name, email, dept_code, password_hash) VALUES
    ( 1, '011221001', 'Sadia Islam',           'sadia.islam@example.edu',               'CSE', '-'),
    ( 2, '011221002', 'Imran Hossain',         'imran.hossain@example.edu',             'EEE', '-'),
    ( 3, '011221003', 'Nusrat Jahan',          'nusrat.jahan@example.edu',              'BBA', '-'),
    ( 4, '011221004', 'Arif Mahmud',           'arif.mahmud@example.edu',               'CSE', '-'),
    ( 5, '011221005', 'Tasnima Akter',         'tasnima.akter@example.edu',             'CE', '-'),
    ( 6, '011221006', 'Shakib Al Mamun',       'shakib.al.mamun@example.edu',           'ECO', '-'),
    ( 7, '011221007', 'Aisha Rahman',          'aisha.rahman@example.edu',              'CSE', '-'),
    ( 8, '011221008', 'Rafiqul Islam',         'rafiqul.islam@example.edu',             'EEE', '-'),
    ( 9, '011221009', 'Mehedi Hasan',          'mehedi.hasan@example.edu',              'BBA', '-'),
    (10, '011221010', 'Nadia Karim',           'nadia.karim@example.edu',               'CSE', '-'),
    (11, '011221011', 'Tanvir Ahmed',          'tanvir.ahmed@example.edu',              'CE', '-'),
    (12, '011221012', 'Farhana Akter',         'farhana.akter@example.edu',             'CSE', '-'),
    (13, '011221013', 'Sajid Hossain',         'sajid.hossain@example.edu',             'ECO', '-'),
    (14, '011221014', 'Sharmin Sultana',       'sharmin.sultana@example.edu',           'CSE', '-'),
    (15, '011221015', 'Mahmudul Karim',        'mahmudul.karim@example.edu',            'EEE', '-'),
    (16, '011221016', 'Rezaul Haque',          'rezaul.haque@example.edu',              'BBA', '-'),
    (17, '011221017', 'Tahmina Begum',         'tahmina.begum@example.edu',             'ECO', '-'),
    (18, '011221018', 'Jannatul Ferdous',      'jannatul.ferdous@example.edu',          'CSE', '-'),
    (19, '011221019', 'Kamrul Hasan',          'kamrul.hasan@example.edu',              'CE', '-'),
    (20, '011221020', 'Sumaiya Khan',          'sumaiya.khan@example.edu',              'CSE', '-'),
    (21, '011221021', 'Rakib Uddin',           'rakib.uddin@example.edu',               'EEE', '-'),
    (22, '011221022', 'Lamia Chowdhury',       'lamia.chowdhury@example.edu',           'BBA', '-'),
    (23, '011221023', 'Sabbir Alam',           'sabbir.alam@example.edu',               'CSE', '-'),
    (24, '011221024', 'Anika Das',             'anika.das@example.edu',                 'ECO', '-'),
    (25, '011221025', 'Nayeem Sarker',         'nayeem.sarker@example.edu',             'CE', '-'),
    (26, '011221026', 'Raisa Kabir',           'raisa.kabir@example.edu',               'CSE', '-'),
    (27, '011221027', 'Fahim Talukder',        'fahim.talukder@example.edu',            'EEE', '-'),
    (28, '011221028', 'Maliha Siddique',       'maliha.siddique@example.edu',           'BBA', '-'),
    (29, '011221029', 'Zahid Bhuiyan',         'zahid.bhuiyan@example.edu',             'CSE', '-'),
    (30, '011221030', 'Puja Saha',             'puja.saha@example.edu',                 'ECO', '-'),
    (31, '011221031', 'Ashraful Mia',          'ashraful.mia@example.edu',              'CE', '-'),
    (32, '011221032', 'Fariha Noor',           'fariha.noor@example.edu',               'CSE', '-'),
    (33, '011221033', 'Shahriar Kabir Rumi',   'shahriar.kabir.rumi@example.edu',       'EEE', '-'),
    (34, '011221034', 'Samira Haque',          'samira.haque@example.edu',              'BBA', '-'),
    (35, '011221035', 'Tawsif Rahman',         'tawsif.rahman@example.edu',             'CSE', '-'),
    (36, '011221036', 'Moumita Roy',           'moumita.roy@example.edu',               'ECO', '-'),
    (37, '011221037', 'Raihan Chowdhury',      'raihan.chowdhury@example.edu',          'CE', '-'),
    (38, '011221038', 'Nabila Hossain',        'nabila.hossain@example.edu',            'CSE', '-'),
    (39, '011221039', 'Partha Barua',          'partha.barua@example.edu',              'EEE', '-'),
    (40, '011221040', 'Ritu Akter',            'ritu.akter@example.edu',                'BBA', '-'),
    (41, '011221041', 'Nafis Iqbal Mahmud',    'nafis.iqbal.mahmud@example.edu',        'CSE', '-'),
    (42, '011221042', 'Shaila Parvin',         'shaila.parvin@example.edu',             'ECO', '-'),
    (43, '011221043', 'Rifat Khan',            'rifat.khan@example.edu',                'CE', '-'),
    (44, '011221044', 'Ishrat Zaman',          'ishrat.zaman@example.edu',              'CSE', '-'),
    (45, '011221045', 'Dipto Das',             'dipto.das@example.edu',                 'EEE', '-'),
    (46, '011221046', 'Humaira Islam',         'humaira.islam@example.edu',             'BBA', '-'),
    (47, '011221047', 'Sohel Rana Mridha',     'sohel.rana.mridha@example.edu',         'CSE', '-'),
    (48, '011221048', 'Afsana Mim',            'afsana.mim@example.edu',                'ECO', '-'),
    (49, '011221049', 'Habibur Rahman Sujon',  'habibur.rahman.sujon@example.edu',      'CE', '-'),
    (50, '011221050', 'Zarin Tasnim',          'zarin.tasnim@example.edu',              'CSE', '-'),
    (51, '011221051', 'Anik Chakma',           'anik.chakma@example.edu',               'EEE', '-'),
    (52, '011221052', 'Mahbuba Alam',          'mahbuba.alam@example.edu',              'BBA', '-'),
    (53, '011221053', 'Ridwan Ahmed',          'ridwan.ahmed@example.edu',              'CSE', '-'),
    (54, '011221054', 'Sraboni Dey',           'sraboni.dey@example.edu',               'ECO', '-'),
    (55, '011221055', 'Adnan Siddique',        'adnan.siddique@example.edu',            'CE', '-'),
    (56, '011221056', 'Tanjila Haque',         'tanjila.haque@example.edu',             'CSE', '-'),
    (57, '011221057', 'Jubayer Hossain',       'jubayer.hossain@example.edu',           'EEE', '-'),
    (58, '011221058', 'Rubaiya Karim',         'rubaiya.karim@example.edu',             'BBA', '-'),
    (59, '011221059', 'Shafin Ahmed Joy',      'shafin.ahmed.joy@example.edu',          'CSE', '-'),
    (60, '011221060', 'Priyanka Roy',          'priyanka.roy@example.edu',              'ECO', '-'),
    (61, '011221061', 'Tareq Bhuiyan',         'tareq.bhuiyan@example.edu',             'CE', '-'),
    (62, '011221062', 'Nishat Anjum',          'nishat.anjum@example.edu',              'CSE', '-'),
    (63, '011221063', 'Yasin Arafat Emon',     'yasin.arafat.emon@example.edu',         'EEE', '-'),
    (64, '011221064', 'Orpa Sarker',           'orpa.sarker@example.edu',               'BBA', '-'),
    (65, '011221065', 'Abir Talukder',         'abir.talukder@example.edu',             'CSE', '-'),
    (66, '011221066', 'Mithila Sen',           'mithila.sen@example.edu',               'ECO', '-'),
    (67, '011221067', 'Farhan Uddin',          'farhan.uddin@example.edu',              'CE', '-'),
    (68, '011221068', 'Tania Sultana',         'tania.sultana@example.edu',             'CSE', '-'),
    (69, '011221069', 'Alvi Rahman',           'alvi.rahman@example.edu',               'EEE', '-'),
    (70, '011221070', 'Rumana Yasmin',         'rumana.yasmin@example.edu',             'BBA', '-'),
    (71, '011221071', 'Ishraq Karim',          'ishraq.karim@example.edu',              'CSE', '-'),
    (72, '011221072', 'Samiul Basir',          'samiul.basir@example.edu',              'ECO', '-');

-- The first 60 registered before last year's election, the rest this year.
-- Three are still waiting for an officer to check them: 6, 67 and 72.
UPDATE voters
   SET password_hash = '$2y$10$O7ehNgu1nToa4mfUUygkrONUssS/4vu6uhBFOuVtqtEP91ASLsVCy',
       registered_at = UTC_TIMESTAMP() - INTERVAL IF(voter_id <= 60, 400, 20) DAY;
UPDATE voters
   SET verified_at = registered_at + INTERVAL 5 DAY
 WHERE voter_id NOT IN (6, 67, 72);

-- Last year's election: three papers, 54 signatures, 162 papers in the box.
INSERT INTO elections (election_id, title, description, opens_at, closes_at, published_at, created_by)
SELECT 1, CONCAT('Student council ', YEAR(t.opens_at + INTERVAL 2 DAY)),
       'The yearly vote for president, vice president and general secretary.',
       t.opens_at, t.opens_at + INTERVAL 54 HOUR, t.opens_at - INTERVAL 7 DAY, 1
  FROM (SELECT CAST(UTC_DATE() AS DATETIME) - INTERVAL 1 YEAR + INTERVAL 4 HOUR AS opens_at) AS t;

INSERT INTO positions (position_id, election_id, title, paper_order) VALUES
    (1, 1, 'President',         1),
    (2, 1, 'Vice president',    2),
    (3, 1, 'General secretary', 3);

INSERT INTO candidates (candidate_id, position_id, voter_id, symbol_code, pledge) VALUES
    (1, 1, NULL, 'none',     ''),
    (2, 1, 14,   'cup',      'Longer canteen hours and a quiet study room in every building.'),
    (3, 1, 15,   'plane',    'Repair the lab equipment first, then buy new.'),
    (4, 2, NULL, 'none',     ''),
    (5, 2, 16,   'camera',   'A career fair every term.'),
    (6, 2, 17,   'bell',     'Evening buses for students with late classes.'),
    (7, 3, NULL, 'none',     ''),
    (8, 3, 18,   'bulb',     'A written answer to every complaint within a week.'),
    (9, 3, 19,   'backpack', 'One calendar for every club and every exam.');

-- 54 of the 59 students who could vote did.
INSERT INTO turnout (election_id, voter_id, voted_at)
SELECT 1, v.voter_id, e.opens_at + INTERVAL MOD(v.voter_id * 47, 3200) MINUTE
  FROM voters v
  JOIN elections e ON e.election_id = 1
 WHERE v.voter_id <= 60
   AND v.voter_id NOT IN (5, 6, 21, 29, 41, 58);

-- One paper for each signature and position. The vice president's race is a tie,
-- so that the results page has one to show.
INSERT INTO ballots (ballot_id, candidate_id)
SELECT random_id(), r.candidate_id
  FROM (SELECT ROW_NUMBER() OVER (ORDER BY voter_id) AS n FROM turnout WHERE election_id = 1) AS s
  JOIN (SELECT 1 AS candidate_id, 1 AS first_n, 3 AS last_n
        UNION ALL SELECT 2,  4, 30
        UNION ALL SELECT 3, 31, 54
        UNION ALL SELECT 4,  1,  4
        UNION ALL SELECT 5,  5, 29
        UNION ALL SELECT 6, 30, 54
        UNION ALL SELECT 7,  1,  4
        UNION ALL SELECT 8,  5, 35
        UNION ALL SELECT 9, 36, 54) AS r ON s.n BETWEEN r.first_n AND r.last_n;


-- BallotGuard 4 of 8: the rules of the election
--
-- These triggers hold no matter who is asking: the website, phpMyAdmin or
-- someone typing SQL as root.

SET NAMES utf8mb4 COLLATE utf8mb4_unicode_ci;
USE voting_db;

DELIMITER //

-- The register ---------------------------------------------------------------

CREATE TRIGGER turnout_before_insert BEFORE INSERT ON turnout FOR EACH ROW
BEGIN
    DECLARE v_state VARCHAR(9);
    DECLARE v_verified_at DATETIME;

    SELECT election_state(published_at, opens_at, closes_at) INTO v_state
      FROM elections WHERE election_id = NEW.election_id;
    SELECT verified_at INTO v_verified_at
      FROM voters WHERE voter_id = NEW.voter_id;

    IF v_state IS NULL OR v_state = 'DRAFT' THEN CALL refuse('There is no such election'); END IF;
    IF v_state = 'UPCOMING' THEN CALL refuse('Voting has not started yet'); END IF;
    IF v_state = 'CLOSED' THEN CALL refuse('Voting has ended'); END IF;
    IF v_verified_at IS NULL THEN CALL refuse('An officer has to check this student before they can vote'); END IF;

    SET NEW.voted_at = utc_now();
END//

CREATE TRIGGER turnout_after_insert AFTER INSERT ON turnout FOR EACH ROW
BEGIN
    DECLARE v_code CHAR(9);
    SELECT student_code INTO v_code FROM voters WHERE voter_id = NEW.voter_id;
    INSERT INTO audit_log (actor, event, detail)
    VALUES (v_code, 'VOTED', CONCAT('Signed the register of election ', NEW.election_id));
END//

CREATE TRIGGER turnout_before_update BEFORE UPDATE ON turnout FOR EACH ROW
BEGIN
    CALL refuse('The signed register cannot be changed');
END//

CREATE TRIGGER turnout_before_delete BEFORE DELETE ON turnout FOR EACH ROW
BEGIN
    CALL refuse('The signed register cannot be changed');
END//

-- The box --------------------------------------------------------------------

-- Every signature puts exactly one paper for each position into the box,
-- because "None of these" is a choice like any other. So a box that would hold
-- more papers than signatures is being stuffed.
CREATE TRIGGER ballots_before_insert BEFORE INSERT ON ballots FOR EACH ROW
BEGIN
    DECLARE v_position_id INT UNSIGNED;
    DECLARE v_election_id INT UNSIGNED;
    DECLARE v_state VARCHAR(9);
    DECLARE v_room BIGINT;

    SELECT p.position_id, p.election_id, election_state(e.published_at, e.opens_at, e.closes_at)
      INTO v_position_id, v_election_id, v_state
      FROM candidates c
      JOIN positions p ON p.position_id = c.position_id
      JOIN elections e ON e.election_id = p.election_id
     WHERE c.candidate_id = NEW.candidate_id;

    IF v_state IS NULL THEN CALL refuse('There is no such candidate'); END IF;
    IF v_state <> 'OPEN' THEN CALL refuse('The box is only open while people are voting'); END IF;

    SELECT CAST((SELECT COUNT(*) FROM turnout WHERE election_id = v_election_id) AS SIGNED)
         - CAST((SELECT COUNT(*)
                   FROM ballots b
                   JOIN candidates c ON c.candidate_id = b.candidate_id
                  WHERE c.position_id = v_position_id) AS SIGNED)
      INTO v_room;
    IF v_room < 1 THEN CALL refuse('There would be more papers in the box than signatures in the register'); END IF;

    SET NEW.ballot_id = random_id();
END//

CREATE TRIGGER ballots_before_update BEFORE UPDATE ON ballots FOR EACH ROW
BEGIN
    CALL refuse('A paper in the box cannot be changed');
END//

CREATE TRIGGER ballots_before_delete BEFORE DELETE ON ballots FOR EACH ROW
BEGIN
    CALL refuse('A paper cannot be taken out of the box');
END//

-- The log --------------------------------------------------------------------

-- Locking the end of the chain makes the entries queue up, one after another.
CREATE TRIGGER audit_log_before_insert BEFORE INSERT ON audit_log FOR EACH ROW
BEGIN
    DECLARE v_last_id BIGINT UNSIGNED;
    DECLARE v_last_hash BINARY(32);

    SELECT last_id, last_hash INTO v_last_id, v_last_hash
      FROM audit_head WHERE head_id = 1 FOR UPDATE;

    SET NEW.entry_id = v_last_id + 1;
    SET NEW.happened_at = utc_now();
    SET NEW.db_account = SESSION_USER();
    SET NEW.prev_hash = v_last_hash;
    SET NEW.entry_hash = audit_hash(NEW.prev_hash, NEW.entry_id, NEW.happened_at, NEW.db_account,
                                    NEW.actor, NEW.event, NEW.detail);

    UPDATE audit_head SET last_id = NEW.entry_id, last_hash = NEW.entry_hash WHERE head_id = 1;
END//

CREATE TRIGGER audit_log_before_update BEFORE UPDATE ON audit_log FOR EACH ROW
BEGIN
    CALL refuse('The log can only be added to');
END//

CREATE TRIGGER audit_log_before_delete BEFORE DELETE ON audit_log FOR EACH ROW
BEGIN
    CALL refuse('The log can only be added to');
END//

-- Elections ------------------------------------------------------------------

CREATE TRIGGER elections_before_insert BEFORE INSERT ON elections FOR EACH ROW
BEGIN
    SET NEW.published_at = NULL; -- every election starts as a draft
END//

CREATE TRIGGER elections_after_insert AFTER INSERT ON elections FOR EACH ROW
BEGIN
    INSERT INTO audit_log (actor, event, detail)
    VALUES (acting_officer(), 'ELECTION DRAFTED', CONCAT(NEW.election_id, ': ', NEW.title));
END//

CREATE TRIGGER elections_before_update BEFORE UPDATE ON elections FOR EACH ROW
BEGIN
    DECLARE v_state VARCHAR(9) DEFAULT election_state(OLD.published_at, OLD.opens_at, OLD.closes_at);
    DECLARE v_papers INT DEFAULT 0;
    DECLARE v_empty INT DEFAULT 0;

    IF v_state IN ('OPEN', 'CLOSED') THEN
        CALL refuse('This election has started, so nothing about it can change');
    END IF;

    IF v_state = 'UPCOMING' THEN
        -- The one change allowed is to withdraw it, and nothing else with it.
        IF NEW.published_at IS NOT NULL
           OR NOT (NEW.election_id = OLD.election_id AND NEW.title = OLD.title AND NEW.description = OLD.description
                   AND NEW.opens_at = OLD.opens_at AND NEW.closes_at = OLD.closes_at AND NEW.created_by = OLD.created_by) THEN
            CALL refuse('Withdraw the election before you change it');
        END IF;
    END IF;

    IF v_state = 'DRAFT' AND NEW.published_at IS NOT NULL THEN
        IF NEW.closes_at <= utc_now() THEN
            CALL refuse('The closing time has already passed');
        END IF;
        SELECT COUNT(*), COALESCE(SUM(NOT EXISTS (SELECT 1 FROM candidates c
                                                   WHERE c.position_id = p.position_id AND c.voter_id IS NOT NULL)), 0)
          INTO v_papers, v_empty
          FROM positions p WHERE p.election_id = OLD.election_id;
        IF v_papers = 0 THEN CALL refuse('Add a position before you publish'); END IF;
        IF v_empty > 0 THEN CALL refuse('Every position needs at least one candidate'); END IF;
        SET NEW.published_at = utc_now();
    END IF;
END//

CREATE TRIGGER elections_after_update AFTER UPDATE ON elections FOR EACH ROW
BEGIN
    IF OLD.published_at IS NULL AND NEW.published_at IS NOT NULL THEN
        INSERT INTO audit_log (actor, event, detail)
        VALUES (acting_officer(), 'ELECTION PUBLISHED', CONCAT(NEW.election_id, ': ', NEW.title));
    END IF;
    IF OLD.published_at IS NOT NULL AND NEW.published_at IS NULL THEN
        INSERT INTO audit_log (actor, event, detail)
        VALUES (acting_officer(), 'ELECTION WITHDRAWN', CONCAT(NEW.election_id, ': ', NEW.title));
    END IF;
END//

CREATE TRIGGER elections_before_delete BEFORE DELETE ON elections FOR EACH ROW
BEGIN
    IF OLD.published_at IS NOT NULL THEN CALL refuse('Only a draft can be deleted'); END IF;
END//

CREATE TRIGGER elections_after_delete AFTER DELETE ON elections FOR EACH ROW
BEGIN
    INSERT INTO audit_log (actor, event, detail)
    VALUES (acting_officer(), 'DRAFT DELETED', CONCAT(OLD.election_id, ': ', OLD.title));
END//

-- Ballot papers --------------------------------------------------------------

CREATE TRIGGER positions_before_insert BEFORE INSERT ON positions FOR EACH ROW
BEGIN
    IF NOT is_draft(NEW.election_id) THEN CALL refuse('The ballot papers are final once the election is published'); END IF;
END//

CREATE TRIGGER positions_after_insert AFTER INSERT ON positions FOR EACH ROW
BEGIN
    INSERT INTO candidates (position_id, voter_id, symbol_code) VALUES (NEW.position_id, NULL, 'none');
END//

CREATE TRIGGER positions_before_update BEFORE UPDATE ON positions FOR EACH ROW
BEGIN
    IF NOT is_draft(OLD.election_id) OR NOT is_draft(NEW.election_id) THEN
        CALL refuse('The ballot papers are final once the election is published');
    END IF;
END//

CREATE TRIGGER positions_before_delete BEFORE DELETE ON positions FOR EACH ROW
BEGIN
    IF NOT is_draft(OLD.election_id) THEN CALL refuse('The ballot papers are final once the election is published'); END IF;
END//

CREATE PROCEDURE check_candidate(IN p_candidate_id INT UNSIGNED, IN p_position_id INT UNSIGNED, IN p_voter_id INT UNSIGNED)
    READS SQL DATA
BEGIN
    DECLARE v_election_id INT UNSIGNED;
    DECLARE v_verified_at DATETIME;

    SELECT election_id INTO v_election_id FROM positions WHERE position_id = p_position_id;
    IF NOT is_draft(v_election_id) THEN
        CALL refuse('The ballot papers are final once the election is published');
    END IF;

    IF p_voter_id IS NOT NULL THEN
        SELECT verified_at INTO v_verified_at FROM voters WHERE voter_id = p_voter_id;
        IF v_verified_at IS NULL THEN
            CALL refuse('An officer has to check this student before they can stand');
        END IF;
        IF EXISTS (SELECT 1
                     FROM candidates c
                     JOIN positions p ON p.position_id = c.position_id
                    WHERE p.election_id = v_election_id
                      AND c.voter_id = p_voter_id
                      AND c.candidate_id <> p_candidate_id) THEN
            CALL refuse('This student already stands in this election');
        END IF;
    END IF;
END//

CREATE TRIGGER candidates_before_insert BEFORE INSERT ON candidates FOR EACH ROW
BEGIN
    CALL check_candidate(0, NEW.position_id, NEW.voter_id);
END//

CREATE TRIGGER candidates_before_update BEFORE UPDATE ON candidates FOR EACH ROW
BEGIN
    CALL check_candidate(OLD.candidate_id, OLD.position_id, NULL);
    CALL check_candidate(OLD.candidate_id, NEW.position_id, NEW.voter_id);
END//

CREATE TRIGGER candidates_before_delete BEFORE DELETE ON candidates FOR EACH ROW
BEGIN
    CALL check_candidate(OLD.candidate_id, OLD.position_id, NULL);
    IF OLD.voter_id IS NULL THEN CALL refuse('Every ballot paper keeps its "None of these" line'); END IF;
END//

-- Students -------------------------------------------------------------------

CREATE TRIGGER voters_before_insert BEFORE INSERT ON voters FOR EACH ROW
BEGIN
    SET NEW.registered_at = utc_now();
    SET NEW.verified_at = NULL; -- nobody can register as already checked
END//

CREATE TRIGGER voters_after_insert AFTER INSERT ON voters FOR EACH ROW
BEGIN
    INSERT INTO audit_log (actor, event, detail) VALUES (NEW.student_code, 'REGISTERED', 'Waiting for an officer');
END//

CREATE TRIGGER voters_before_update BEFORE UPDATE ON voters FOR EACH ROW
BEGIN
    IF OLD.verified_at IS NOT NULL AND NEW.student_code <> OLD.student_code THEN
        CALL refuse('The ID of a checked student cannot change');
    END IF;
    IF OLD.verified_at IS NOT NULL AND NEW.verified_at IS NULL
       AND (EXISTS (SELECT 1 FROM turnout WHERE voter_id = OLD.voter_id)
            OR EXISTS (SELECT 1 FROM candidates WHERE voter_id = OLD.voter_id)) THEN
        CALL refuse('This student has already voted or stood for election');
    END IF;
    IF OLD.verified_at IS NULL AND NEW.verified_at IS NOT NULL THEN
        SET NEW.verified_at = utc_now();
    END IF;
END//

CREATE TRIGGER voters_after_update AFTER UPDATE ON voters FOR EACH ROW
BEGIN
    IF OLD.verified_at IS NULL AND NEW.verified_at IS NOT NULL THEN
        INSERT INTO audit_log (actor, event, detail) VALUES (acting_officer(), 'STUDENT CHECKED', NEW.student_code);
    END IF;
    IF OLD.verified_at IS NOT NULL AND NEW.verified_at IS NULL THEN
        INSERT INTO audit_log (actor, event, detail) VALUES (acting_officer(), 'CHECK REMOVED', NEW.student_code);
    END IF;
END//

DELIMITER ;

INSERT INTO audit_log (actor, event, detail) VALUES ('installer', 'LOG STARTED', 'The rules are switched on');


-- BallotGuard 5 of 8: what the website is allowed to do
--
-- The website never writes to a table. It calls these, and they change tables
-- in one step or not at all.

SET NAMES utf8mb4 COLLATE utf8mb4_unicode_ci;
USE voting_db;

DELIMITER //

-- Every change is logged, and the log is a chain, so changes have to queue up.
-- Each procedure takes its place in the queue before it looks at anything. That
-- way it always decides on the newest data, and two of them can't deadlock.
CREATE PROCEDURE take_turn()
    MODIFIES SQL DATA
BEGIN
    DECLARE v_last_id BIGINT UNSIGNED;
    START TRANSACTION;
    SELECT last_id INTO v_last_id FROM audit_head WHERE head_id = 1 FOR UPDATE;
END//

-- Signing in -----------------------------------------------------------------

CREATE PROCEDURE refuse_if_locked(IN p_account VARCHAR(60))
    READS SQL DATA
BEGIN
    IF (SELECT COUNT(*) FROM login_failures
         WHERE account = p_account AND failed_at > utc_now() - INTERVAL 15 MINUTE) >= 5 THEN
        CALL refuse('Too many wrong passwords. Wait 15 minutes and try again');
    END IF;
END//

CREATE PROCEDURE note_login_failure(IN p_account VARCHAR(60))
    MODIFIES SQL DATA
BEGIN
    DELETE FROM login_failures WHERE failed_at < utc_now() - INTERVAL 1 DAY;
    INSERT INTO login_failures (account, failed_at) VALUES (p_account, utc_now());
END//

CREATE PROCEDURE clear_login_failures(IN p_account VARCHAR(60))
    MODIFIES SQL DATA
BEGIN
    DELETE FROM login_failures WHERE account = p_account;
END//

-- The website compares the password with the hash, then forgets the hash.
CREATE PROCEDURE voter_login(IN p_student_code VARCHAR(20))
    READS SQL DATA
BEGIN
    CALL refuse_if_locked(CONCAT('student ', p_student_code));
    SELECT voter_id, student_code, full_name, password_hash, verified_at IS NOT NULL AS checked
      FROM voters WHERE student_code = p_student_code;
END//

CREATE PROCEDURE officer_login(IN p_username VARCHAR(40))
    READS SQL DATA
BEGIN
    CALL refuse_if_locked(CONCAT('officer ', p_username));
    SELECT officer_id, username, full_name, password_hash, role
      FROM officers WHERE username = p_username;
END//

CREATE PROCEDURE register_voter(IN p_student_code VARCHAR(20), IN p_full_name VARCHAR(80), IN p_email VARCHAR(120),
                                IN p_dept_code VARCHAR(8), IN p_password_hash VARCHAR(255))
    MODIFIES SQL DATA
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    CALL take_turn();
    IF p_student_code NOT REGEXP '^[0-9]{9}$' THEN CALL refuse('A student ID has 9 digits'); END IF;
    IF CHAR_LENGTH(TRIM(p_full_name)) < 3 THEN CALL refuse('Write your full name'); END IF;
    IF p_email NOT LIKE '_%@_%._%' THEN CALL refuse('Write your email address, like name@example.edu'); END IF;
    IF NOT EXISTS (SELECT 1 FROM departments WHERE dept_code = p_dept_code) THEN
        CALL refuse('Choose your department');
    END IF;
    IF EXISTS (SELECT 1 FROM voters WHERE student_code = p_student_code) THEN
        CALL refuse('This student ID is already registered');
    END IF;
    IF EXISTS (SELECT 1 FROM voters WHERE email = p_email) THEN
        CALL refuse('This email address is already registered');
    END IF;
    INSERT INTO voters (student_code, full_name, email, dept_code, password_hash)
    VALUES (p_student_code, TRIM(p_full_name), LOWER(TRIM(p_email)), p_dept_code, p_password_hash);
    COMMIT;
END//

-- Voting ---------------------------------------------------------------------

CREATE PROCEDURE voted_in(IN p_voter_id INT UNSIGNED)
    READS SQL DATA
BEGIN
    SELECT election_id FROM turnout WHERE voter_id = p_voter_id ORDER BY election_id;
END//

-- p_choices is a JSON list with one candidate_id for each paper, like [12, 14, 19].
--
-- The signature and the papers are saved together or not at all. Two requests
-- for the same student at the same moment meet at the key of the register: one
-- waits, and is then refused.
CREATE PROCEDURE cast_ballot(IN p_voter_id INT UNSIGNED, IN p_election_id INT UNSIGNED, IN p_choices JSON)
    MODIFIES SQL DATA
BEGIN
    DECLARE v_papers INT DEFAULT 0;
    DECLARE v_marks INT DEFAULT 0;
    DECLARE v_marked_papers INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR 1062 -- duplicate key
    BEGIN
        ROLLBACK;
        CALL refuse('You have already voted in this election');
    END;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    CALL take_turn();

    INSERT INTO turnout (election_id, voter_id) VALUES (p_election_id, p_voter_id);

    SELECT COUNT(*) INTO v_papers FROM positions WHERE election_id = p_election_id;
    SELECT COUNT(*), COUNT(DISTINCT c.position_id) INTO v_marks, v_marked_papers
      FROM candidates c
      JOIN positions p ON p.position_id = c.position_id
     WHERE p.election_id = p_election_id
       AND JSON_CONTAINS(p_choices, CAST(c.candidate_id AS CHAR));

    IF p_choices IS NULL OR JSON_LENGTH(p_choices) <> v_papers
       OR v_marks <> v_papers OR v_marked_papers <> v_papers THEN
        CALL refuse('Put exactly one mark on every paper');
    END IF;

    INSERT INTO ballots (ballot_id, candidate_id)
    SELECT random_id(), c.candidate_id
      FROM candidates c
      JOIN positions p ON p.position_id = c.position_id
     WHERE p.election_id = p_election_id
       AND JSON_CONTAINS(p_choices, CAST(c.candidate_id AS CHAR));

    COMMIT;
END//

-- Running an election --------------------------------------------------------

-- Opens the transaction that the procedures below commit or roll back.
CREATE PROCEDURE act_as(IN p_officer_id INT UNSIGNED, IN p_chief_only BOOLEAN)
    MODIFIES SQL DATA
BEGIN
    DECLARE v_role VARCHAR(10);

    CALL take_turn();
    SELECT role INTO v_role FROM officers WHERE officer_id = p_officer_id;
    IF v_role IS NULL THEN CALL refuse('Only an officer can do this'); END IF;
    IF p_chief_only AND v_role <> 'CHIEF' THEN CALL refuse('Only the chief officer can do this'); END IF;
    SET @ballotguard_officer = p_officer_id;
END//

CREATE PROCEDURE check_student(IN p_officer_id INT UNSIGNED, IN p_voter_id INT UNSIGNED)
    MODIFIES SQL DATA
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET @ballotguard_officer = NULL;
        RESIGNAL;
    END;

    CALL act_as(p_officer_id, FALSE);
    IF NOT EXISTS (SELECT 1 FROM voters WHERE voter_id = p_voter_id) THEN CALL refuse('There is no such student'); END IF;
    UPDATE voters SET verified_at = utc_now() WHERE voter_id = p_voter_id AND verified_at IS NULL;
    COMMIT;
    SET @ballotguard_officer = NULL;
END//

CREATE PROCEDURE new_election(IN p_officer_id INT UNSIGNED, IN p_title VARCHAR(120), IN p_description VARCHAR(400),
                              IN p_opens_at DATETIME, IN p_closes_at DATETIME)
    MODIFIES SQL DATA
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET @ballotguard_officer = NULL;
        RESIGNAL;
    END;

    CALL act_as(p_officer_id, FALSE);
    IF CHAR_LENGTH(TRIM(p_title)) < 3 THEN CALL refuse('Give the election a name'); END IF;
    IF p_opens_at IS NULL OR p_closes_at IS NULL OR p_closes_at <= p_opens_at THEN
        CALL refuse('The closing time has to be after the opening time');
    END IF;
    IF EXISTS (SELECT 1 FROM elections WHERE title = TRIM(p_title)) THEN
        CALL refuse('There is already an election with this name');
    END IF;
    INSERT INTO elections (title, description, opens_at, closes_at, created_by)
    VALUES (TRIM(p_title), TRIM(p_description), p_opens_at, p_closes_at, p_officer_id);
    COMMIT;
    SET @ballotguard_officer = NULL;
    SELECT election_id AS id FROM elections WHERE title = TRIM(p_title);
END//

CREATE PROCEDURE new_position(IN p_officer_id INT UNSIGNED, IN p_election_id INT UNSIGNED, IN p_title VARCHAR(80))
    MODIFIES SQL DATA
BEGIN
    DECLARE v_order INT;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET @ballotguard_officer = NULL;
        RESIGNAL;
    END;

    CALL act_as(p_officer_id, FALSE);
    IF CHAR_LENGTH(TRIM(p_title)) < 3 THEN CALL refuse('Give the position a name'); END IF;
    IF EXISTS (SELECT 1 FROM positions WHERE election_id = p_election_id AND title = TRIM(p_title)) THEN
        CALL refuse('This election already has that position');
    END IF;
    SELECT COALESCE(MAX(paper_order), 0) + 1 INTO v_order FROM positions WHERE election_id = p_election_id;
    INSERT INTO positions (election_id, title, paper_order) VALUES (p_election_id, TRIM(p_title), v_order);
    COMMIT;
    SET @ballotguard_officer = NULL;
    SELECT position_id AS id FROM positions WHERE election_id = p_election_id AND title = TRIM(p_title);
END//

CREATE PROCEDURE new_candidate(IN p_officer_id INT UNSIGNED, IN p_position_id INT UNSIGNED, IN p_student_code VARCHAR(20),
                               IN p_symbol_code VARCHAR(16), IN p_pledge VARCHAR(160))
    MODIFIES SQL DATA
BEGIN
    DECLARE v_voter_id INT UNSIGNED;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET @ballotguard_officer = NULL;
        RESIGNAL;
    END;

    CALL act_as(p_officer_id, FALSE);
    SELECT voter_id INTO v_voter_id FROM voters WHERE student_code = p_student_code;
    IF v_voter_id IS NULL THEN CALL refuse('No student has this ID'); END IF;
    IF NOT EXISTS (SELECT 1 FROM symbols WHERE symbol_code = p_symbol_code AND symbol_code <> 'none') THEN
        CALL refuse('Choose a symbol for the candidate');
    END IF;
    IF EXISTS (SELECT 1 FROM candidates WHERE position_id = p_position_id AND symbol_code = p_symbol_code) THEN
        CALL refuse('Another candidate on this paper has that symbol');
    END IF;
    INSERT INTO candidates (position_id, voter_id, symbol_code, pledge)
    VALUES (p_position_id, v_voter_id, p_symbol_code, TRIM(p_pledge));
    COMMIT;
    SET @ballotguard_officer = NULL;
    SELECT candidate_id AS id FROM candidates WHERE position_id = p_position_id AND voter_id = v_voter_id;
END//

CREATE PROCEDURE remove_position(IN p_officer_id INT UNSIGNED, IN p_position_id INT UNSIGNED)
    MODIFIES SQL DATA
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET @ballotguard_officer = NULL;
        RESIGNAL;
    END;

    CALL act_as(p_officer_id, FALSE);
    DELETE FROM positions WHERE position_id = p_position_id;
    COMMIT;
    SET @ballotguard_officer = NULL;
END//

CREATE PROCEDURE remove_candidate(IN p_officer_id INT UNSIGNED, IN p_candidate_id INT UNSIGNED)
    MODIFIES SQL DATA
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET @ballotguard_officer = NULL;
        RESIGNAL;
    END;

    CALL act_as(p_officer_id, FALSE);
    DELETE FROM candidates WHERE candidate_id = p_candidate_id;
    COMMIT;
    SET @ballotguard_officer = NULL;
END//

CREATE PROCEDURE publish_election(IN p_officer_id INT UNSIGNED, IN p_election_id INT UNSIGNED)
    MODIFIES SQL DATA
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET @ballotguard_officer = NULL;
        RESIGNAL;
    END;

    CALL act_as(p_officer_id, TRUE);
    IF NOT is_draft(p_election_id) THEN CALL refuse('This election is not a draft'); END IF;
    UPDATE elections SET published_at = utc_now() WHERE election_id = p_election_id;
    COMMIT;
    SET @ballotguard_officer = NULL;
END//

-- Possible until the first minute of voting.
CREATE PROCEDURE withdraw_election(IN p_officer_id INT UNSIGNED, IN p_election_id INT UNSIGNED)
    MODIFIES SQL DATA
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET @ballotguard_officer = NULL;
        RESIGNAL;
    END;

    CALL act_as(p_officer_id, TRUE);
    IF is_draft(p_election_id) THEN CALL refuse('This election is still a draft'); END IF;
    UPDATE elections SET published_at = NULL WHERE election_id = p_election_id;
    COMMIT;
    SET @ballotguard_officer = NULL;
END//

CREATE PROCEDURE delete_election(IN p_officer_id INT UNSIGNED, IN p_election_id INT UNSIGNED)
    MODIFIES SQL DATA
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET @ballotguard_officer = NULL;
        RESIGNAL;
    END;

    CALL act_as(p_officer_id, TRUE);
    DELETE FROM elections WHERE election_id = p_election_id;
    COMMIT;
    SET @ballotguard_officer = NULL;
END//

DELIMITER ;


-- BallotGuard 6 of 8: what the website is allowed to read

SET NAMES utf8mb4 COLLATE utf8mb4_unicode_ci;
USE voting_db;

-- The COLLATE makes "state = 'OPEN'" work from every kind of connection.
CREATE VIEW v_elections AS
SELECT e.election_id, e.title, e.description, e.opens_at, e.closes_at,
       election_state(e.published_at, e.opens_at, e.closes_at) COLLATE utf8mb4_unicode_ci AS state,
       (SELECT COUNT(*) FROM positions p WHERE p.election_id = e.election_id) AS papers,
       (SELECT COUNT(*) FROM turnout t WHERE t.election_id = e.election_id) AS voted,
       (SELECT COUNT(*) FROM voters v WHERE v.verified_at < e.closes_at) AS can_vote
  FROM elections e;

CREATE VIEW v_papers AS
SELECT p.election_id, p.position_id, p.paper_order, p.title AS position_title,
       c.candidate_id, c.symbol_code, COALESCE(v.full_name, 'None of these') AS candidate_name,
       v.dept_code, c.pledge, c.voter_id IS NULL AS is_none
  FROM positions p
  JOIN candidates c ON c.position_id = p.position_id
  LEFT JOIN voters v ON v.voter_id = c.voter_id;

-- The count, for closed elections only. While people are voting there are no
-- rows here at all, so nobody can look early.
CREATE VIEW v_results AS
SELECT r.election_id, r.position_id, r.paper_order, r.position_title,
       r.candidate_id, r.symbol_code, r.candidate_name, r.dept_code, r.is_none,
       r.votes, r.papers, r.place,
       CASE WHEN r.place > 1 OR r.votes = 0 THEN ''
            WHEN r.same_votes > 1 THEN 'TIED'
            WHEN r.is_none THEN 'NOBODY ELECTED'
            ELSE 'ELECTED' END AS outcome
  FROM (SELECT p.election_id, p.position_id, p.paper_order, p.title AS position_title,
               c.candidate_id, c.symbol_code, COALESCE(v.full_name, 'None of these') AS candidate_name,
               v.dept_code, c.voter_id IS NULL AS is_none, n.votes,
               SUM(n.votes)  OVER (PARTITION BY p.position_id) AS papers,
               RANK()        OVER (PARTITION BY p.position_id ORDER BY n.votes DESC) AS place,
               COUNT(*)      OVER (PARTITION BY p.position_id, n.votes) AS same_votes
          FROM elections e
          JOIN positions p ON p.election_id = e.election_id
          JOIN candidates c ON c.position_id = p.position_id
          JOIN (SELECT c2.candidate_id, COUNT(b.ballot_id) AS votes
                  FROM candidates c2
                  LEFT JOIN ballots b ON b.candidate_id = c2.candidate_id
                 GROUP BY c2.candidate_id) n ON n.candidate_id = c.candidate_id
          LEFT JOIN voters v ON v.voter_id = c.voter_id
         WHERE election_state(e.published_at, e.opens_at, e.closes_at) = 'CLOSED') r;

-- The check every polling station does: signatures in the register against
-- papers in the box. The difference has to be 0.
CREATE VIEW v_box_check AS
SELECT p.election_id, p.position_id, p.paper_order, p.title AS position_title,
       (SELECT COUNT(*) FROM turnout t WHERE t.election_id = p.election_id) AS signatures,
       (SELECT COUNT(*) FROM ballots b
          JOIN candidates c ON c.candidate_id = b.candidate_id
         WHERE c.position_id = p.position_id) AS papers
  FROM positions p;

CREATE VIEW v_turnout_by_department AS
SELECT e.election_id, d.dept_code, d.name AS department,
       COUNT(v.voter_id) AS can_vote, COUNT(t.voter_id) AS voted
  FROM elections e
 CROSS JOIN departments d
  LEFT JOIN voters v ON v.dept_code = d.dept_code AND v.verified_at < e.closes_at
  LEFT JOIN turnout t ON t.election_id = e.election_id AND t.voter_id = v.voter_id
 GROUP BY e.election_id, d.dept_code, d.name;

CREATE VIEW v_register AS
SELECT voter_id, student_code, full_name, email, dept_code, registered_at, verified_at
  FROM voters;

CREATE VIEW v_audit AS
SELECT a.entry_id, a.happened_at, a.db_account, a.actor, a.event, a.detail,
       (a.prev_hash = COALESCE(before_it.entry_hash, UNHEX(REPEAT('00', 32)))
        AND a.entry_hash = audit_hash(a.prev_hash, a.entry_id, a.happened_at, a.db_account,
                                      a.actor, a.event, a.detail)) AS intact
  FROM audit_log a
  LEFT JOIN audit_log before_it ON before_it.entry_id = a.entry_id - 1;

-- One row. "seal" is the fingerprint of the whole log so far: write it on the
-- signed result sheet, and any later change to the log can be proved.
CREATE VIEW v_audit_check AS
SELECT h.last_id AS written,
       (SELECT COUNT(*) FROM audit_log) AS found,
       (SELECT COUNT(*) FROM v_audit WHERE NOT intact) AS broken,
       COALESCE((SELECT a.entry_hash = h.last_hash FROM audit_log a WHERE a.entry_id = h.last_id), 0) AS end_matches,
       LOWER(HEX(h.last_hash)) AS seal
  FROM audit_head h;


-- BallotGuard 7 of 8: this year's open election
--
-- Made the same way an officer makes one on the website, so if this file runs,
-- the procedures work. It opened two days ago and closes in two weeks.

SET NAMES utf8mb4 COLLATE utf8mb4_unicode_ci;
USE voting_db;

CALL new_election(1,
                  CONCAT('Student council ', YEAR(UTC_DATE() + INTERVAL 14 DAY)),
                  'The yearly vote for president, vice president and general secretary.',
                  CAST(UTC_DATE() AS DATETIME) - INTERVAL 2 DAY + INTERVAL 4 HOUR,
                  CAST(UTC_DATE() AS DATETIME) + INTERVAL 14 DAY + INTERVAL 10 HOUR);

CALL new_position(1, 2, 'President');
CALL new_position(1, 2, 'Vice president');
CALL new_position(1, 2, 'General secretary');

CALL new_candidate(1, 4, '011221007', 'pencil',     'Library labs open all night, paid research work, and every club budget in public.');
CALL new_candidate(1, 4, '011221008', 'plane',      'More shuttle routes, money for hackathons, and a counsellor on campus every day.');
CALL new_candidate(1, 4, '011221009', 'key',        'Mentors from industry, and real help with finding an internship.');
CALL new_candidate(1, 5, '011221010', 'headphones', 'A student portal anyone can improve, and faster help from the IT desk.');
CALL new_candidate(1, 5, '011221011', 'bulb',       'Shaded walkways between buildings, and sports grounds that get repaired.');
CALL new_candidate(1, 6, '011221012', 'glasses',    'Council minutes online every week, with every expense listed.');
CALL new_candidate(1, 6, '011221013', 'bell',       'A student poll every month and a town hall every term.');

CALL publish_election(1, 2);

-- 29 invented students vote. A real election never leaves a list like this.
DELIMITER //
CREATE PROCEDURE demo_votes()
    MODIFIES SQL DATA
BEGIN
    DECLARE v_id INT UNSIGNED DEFAULT 0;
    DECLARE v_choices VARCHAR(60);

    WHILE v_id < 72 DO
        SET v_id = v_id + 1;
        IF (v_id <= 4 OR MOD(v_id, 5) IN (2, 4))
           AND EXISTS (SELECT 1 FROM voters WHERE voter_id = v_id AND verified_at IS NOT NULL) THEN
            SELECT CONCAT('[', GROUP_CONCAT(c.candidate_id), ']') INTO v_choices
              FROM candidates c
             WHERE (c.position_id = 4 AND c.symbol_code =
                        ELT(1 + MOD(v_id + FLOOR(v_id / 5) * 8 + 3, 10),
                            'pencil', 'pencil', 'pencil', 'pencil', 'plane', 'plane', 'plane', 'key', 'key', 'none'))
                OR (c.position_id = 5 AND c.symbol_code =
                        ELT(1 + MOD(v_id + FLOOR(v_id / 5) * 4 + 3, 10),
                            'headphones', 'headphones', 'headphones', 'headphones', 'headphones',
                            'bulb', 'bulb', 'bulb', 'bulb', 'none'))
                OR (c.position_id = 6 AND c.symbol_code =
                        ELT(1 + MOD(v_id + FLOOR(v_id / 5) * 2 + 9, 10),
                            'glasses', 'glasses', 'glasses', 'glasses', 'glasses',
                            'bell', 'bell', 'bell', 'bell', 'none'));
            CALL cast_ballot(v_id, 2, v_choices);
        END IF;
    END WHILE;
END//
DELIMITER ;

CALL demo_votes();
DROP PROCEDURE demo_votes;


-- BallotGuard 8 of 8: the website's own MySQL account
--
-- It can read views and call procedures. It can't read or write a single
-- private table, so a bug in the website can't reveal or change a vote.
--
-- Change the password here and in web/config.php before real use.

SET NAMES utf8mb4 COLLATE utf8mb4_unicode_ci;
USE voting_db;

CREATE USER IF NOT EXISTS 'ballotguard'@'localhost' IDENTIFIED BY 'ballotguard';

GRANT SELECT ON voting_db.departments             TO 'ballotguard'@'localhost';
GRANT SELECT ON voting_db.symbols                 TO 'ballotguard'@'localhost';
GRANT SELECT ON voting_db.v_elections             TO 'ballotguard'@'localhost';
GRANT SELECT ON voting_db.v_papers                TO 'ballotguard'@'localhost';
GRANT SELECT ON voting_db.v_results               TO 'ballotguard'@'localhost';
GRANT SELECT ON voting_db.v_box_check             TO 'ballotguard'@'localhost';
GRANT SELECT ON voting_db.v_turnout_by_department TO 'ballotguard'@'localhost';
GRANT SELECT ON voting_db.v_register              TO 'ballotguard'@'localhost';
GRANT SELECT ON voting_db.v_audit                 TO 'ballotguard'@'localhost';
GRANT SELECT ON voting_db.v_audit_check           TO 'ballotguard'@'localhost';

GRANT EXECUTE ON PROCEDURE voting_db.voter_login          TO 'ballotguard'@'localhost';
GRANT EXECUTE ON PROCEDURE voting_db.officer_login        TO 'ballotguard'@'localhost';
GRANT EXECUTE ON PROCEDURE voting_db.note_login_failure   TO 'ballotguard'@'localhost';
GRANT EXECUTE ON PROCEDURE voting_db.clear_login_failures TO 'ballotguard'@'localhost';
GRANT EXECUTE ON PROCEDURE voting_db.register_voter       TO 'ballotguard'@'localhost';
GRANT EXECUTE ON PROCEDURE voting_db.voted_in             TO 'ballotguard'@'localhost';
GRANT EXECUTE ON PROCEDURE voting_db.cast_ballot          TO 'ballotguard'@'localhost';
GRANT EXECUTE ON PROCEDURE voting_db.check_student        TO 'ballotguard'@'localhost';
GRANT EXECUTE ON PROCEDURE voting_db.new_election         TO 'ballotguard'@'localhost';
GRANT EXECUTE ON PROCEDURE voting_db.new_position         TO 'ballotguard'@'localhost';
GRANT EXECUTE ON PROCEDURE voting_db.new_candidate        TO 'ballotguard'@'localhost';
GRANT EXECUTE ON PROCEDURE voting_db.remove_position      TO 'ballotguard'@'localhost';
GRANT EXECUTE ON PROCEDURE voting_db.remove_candidate     TO 'ballotguard'@'localhost';
GRANT EXECUTE ON PROCEDURE voting_db.publish_election     TO 'ballotguard'@'localhost';
GRANT EXECUTE ON PROCEDURE voting_db.withdraw_election    TO 'ballotguard'@'localhost';
GRANT EXECUTE ON PROCEDURE voting_db.delete_election      TO 'ballotguard'@'localhost';
