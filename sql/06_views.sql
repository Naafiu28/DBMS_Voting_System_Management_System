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
