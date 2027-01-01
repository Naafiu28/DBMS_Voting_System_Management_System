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
