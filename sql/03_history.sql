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
