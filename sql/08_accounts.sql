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
