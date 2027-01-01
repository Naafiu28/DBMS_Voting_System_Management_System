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
