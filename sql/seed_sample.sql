-- Sample University Student Council Election Structure (non-secret metadata)
-- Note: Password-bearing accounts (admins & voters) are seeded via Python PBKDF2 hashing
--       (`python cli.py seed`), so no plaintext passwords are ever stored in SQL.

INSERT OR IGNORE INTO elections (election_id, title, description, status, starts_at, ends_at)
VALUES (
    1,
    'Student Council Election 2026',
    'Annual campus-wide election for President, Vice President, and General Secretary.',
    'ACTIVE',
    '2026-01-01 08:00:00',
    '2026-12-31 20:00:00'
);

INSERT OR IGNORE INTO positions (position_id, election_id, title, display_order) VALUES
    (1, 1, 'President',         1),
    (2, 1, 'Vice President',    2),
    (3, 1, 'General Secretary', 3);

INSERT OR IGNORE INTO candidates (candidate_id, position_id, full_name, department, manifesto) VALUES
    (1, 1, 'Aisha Rahman',   'CSE', '24/7 library labs, research stipends, and transparent club budgets.'),
    (2, 1, 'Rafiqul Islam',  'EEE', 'Expanded shuttle routes, hackathon grants, and mental health clinics.'),
    (3, 1, 'Mehedi Hasan',   'BBA', 'Industry mentorship fairs and stronger internship placement support.'),
    (4, 2, 'Nadia Karim',    'CSE', 'Open-source campus portals and faster IT ticket turnaround.'),
    (5, 2, 'Tanvir Ahmed',   'CE',  'Eco-friendly campus walkways and upgraded sports facilities.'),
    (6, 3, 'Farhana Akter',  'CSE', 'Weekly published council minutes and digital expense tracking.'),
    (7, 3, 'Sajid Hossain',  'ECO', 'Data-driven feedback polls and quarterly town halls.');
