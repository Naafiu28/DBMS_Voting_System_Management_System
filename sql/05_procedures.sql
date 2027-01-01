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
