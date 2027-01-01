# How the database works

## The secret ballot

The usual table for votes has the voter and the candidate in one row. It stops double votes with a unique key, and it also tells everyone with database access who voted for whom. The first version of this project did that.

A polling station solves this with two objects: a register you sign, and a box. So does this schema.

- `turnout (election_id, voter_id, voted_at)` is the register. Its primary key allows one signature for each student.
- `ballots (ballot_id, candidate_id)` is the box. `ballot_id` is a random 128-bit number, so sorting by it says nothing about when a paper arrived. There is no voter and no time.

The cost: the database can no longer check "one paper for each voter" with a key on `ballots`, because a paper doesn't know its voter. Two things replace that key.

1. Every ballot paper has a line "None of these". A voter marks exactly one line on every paper, so every signature puts exactly one paper for each position into the box.
2. That makes a simple count true at all times: for each position, papers = signatures. A trigger on `ballots` refuses a paper that would break it, and the view `v_box_check` shows both numbers to the officers.

`cast_ballot` writes the signature and the papers in one transaction.

## Normal forms

`→` means "determines".

| Table | Key | Depends on the key, and on nothing else |
| --- | --- | --- |
| `departments` | `dept_code`, also `name` | `dept_code → name` |
| `voters` | `voter_id`, also `student_code` and `email` | `voter_id → student_code, full_name, email, dept_code, password_hash, registered_at, verified_at` |
| `officers` | `officer_id`, also `username` | `officer_id → username, full_name, password_hash, role` |
| `elections` | `election_id`, also `title` | `election_id → title, description, opens_at, closes_at, published_at, created_by` |
| `positions` | `position_id`, also `(election_id, title)` and `(election_id, paper_order)` | `position_id → election_id, title, paper_order` |
| `symbols` | `symbol_code`, also `name` | `symbol_code → name` |
| `candidates` | `candidate_id`, also `(position_id, symbol_code)` | `candidate_id → position_id, voter_id, symbol_code, pledge` |
| `turnout` | `(election_id, voter_id)` | `(election_id, voter_id) → voted_at` |
| `ballots` | `ballot_id` | `ballot_id → candidate_id` |

Every determinant is a key, so these tables are in BCNF. Three things that often break it are left out on purpose:

- `ballots` has no `position_id` or `election_id`. Both follow from the candidate, so storing them would allow a paper that contradicts itself.
- `candidates` has no name or department. A candidate is a student, and the name is in `voters`.
- `elections` has no status. `election_state()` works it out from `published_at`, the opening and closing times and the clock, so nobody has to remember to close an election.

`audit_log` stores a hash that could be computed from the rest of the row. That redundancy is the point of it: the two disagree when someone has changed the row. `audit_head` repeats the last entry for speed, and to notice when the last entry is missing.

## Rules in triggers, steps in procedures

Triggers hold the rules that must always be true, whoever is asking. Procedures hold the steps a person takes, and give a clear message when a step isn't possible. The website's account can only call the procedures.

Some details that took work:

- **The clock.** `NOW()` and `UTC_TIMESTAMP()` obey `SET timestamp`, so a session could pretend it is yesterday. `SYSDATE()` doesn't. `utc_now()` uses it and takes the session's time zone back out.
- **`TRUNCATE` skips triggers.** MySQL refuses it on a table that a foreign key points to, so the empty table `truncate_guard` points to `ballots`, `turnout` and `audit_log`.
- **Turns.** The log is a chain, so writes have to queue. Every procedure first locks the end of the chain and only then reads. Without that, MariaDB 11 stopped some votes with error 1020 when 16 students voted at the same moment. The test that found it is still there.
- **Foreign keys that cascade don't fire triggers.** Only drafts can be deleted, and their positions and candidates go with them. The trigger on `elections` is what protects the rest.

## What it can't protect against

- **The owner of the server.** Root can drop a trigger and change a row. That shows afterwards: papers stop matching signatures, or the chain in the log breaks. Officers should write the log's last fingerprint on the signed result sheet, because someone with enough time could rebuild the whole chain.
- **The files under the database.** InnoDB and the binary log remember which rows were written in the same transaction. Someone with the disk can use that to join a signature to its papers. Turn the binary log off for the voting server, or keep the machine where nobody is alone with it.
- **Very small elections.** If one person votes, the count is that person's vote.
- **The phone in the voter's hand.** Online voting can't know who is standing behind the voter. Put the computers in a polling station.
