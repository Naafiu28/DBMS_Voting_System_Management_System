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
