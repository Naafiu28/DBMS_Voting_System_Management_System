// What the database promises, tried on a real server.
import { test, before, describe } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { hasDatabase, run, ask } from './client.mjs';

const install = readFileSync(new URL('../sql/install.sql', import.meta.url), 'utf8');
const attempts = JSON.parse(readFileSync(new URL('../web/attempts.json', import.meta.url), 'utf8'));

async function startAgain() {
  const { error, raw } = await run(`DROP DATABASE IF EXISTS voting_db;\n${install}`, { database: '' });
  assert.equal(error, null, raw);
}

// Skipping is right on a laptop with no MySQL, and wrong on a build server:
// a silently skipped suite reports green and nobody learns the database was
// never touched. This makes that impossible.
test('a build server must have a database to test against', () => {
  if (!process.env.CI) return;
  assert.ok(
    hasDatabase,
    'DB_CLIENT is not set, so every database test below would be skipped and this run would still pass',
  );
});

describe('the database', { skip: !hasDatabase && 'set DB_CLIENT to run these', concurrency: false }, () => {
  let mysql;

  before(async () => {
    await startAgain();
    const [{ version }] = await ask('SELECT VERSION() AS version');
    mysql = !/mariadb/i.test(version);
    console.log(`server: ${version}`);
  });

  test('installing twice stops instead of wiping an election', async () => {
    const { error } = await run(install, { database: '' });
    assert.equal(error.code, 1007);
    const [{ n }] = await ask('SELECT COUNT(*) AS n FROM turnout');
    assert.equal(n, '83');
  });

  test('every signature has one paper for each position', async () => {
    const boxes = await ask('SELECT * FROM v_box_check');
    assert.equal(boxes.length, 6);
    for (const box of boxes) assert.equal(box.papers, box.signatures, box.position_title);
  });

  describe('someone with full SQL access tries to', { concurrency: false }, () => {
    const picture = `SELECT (SELECT COUNT(*) FROM ballots) AS papers,
                            (SELECT SHA2(GROUP_CONCAT(HEX(ballot_id), candidate_id ORDER BY ballot_id), 256) FROM ballots) AS box,
                            (SELECT COUNT(*) FROM turnout) AS signatures,
                            (SELECT COUNT(*) FROM voters) AS students,
                            (SELECT last_id FROM audit_head) AS entries`;
    const long = 'SET SESSION group_concat_max_len = 1000000;';

    for (const attempt of attempts) {
      test(attempt.title.toLowerCase(), async () => {
        const before = await ask(long + picture);
        const { error, rows, raw } = await run(attempt.sql, { as: attempt.as ?? 'root' });
        if (attempt.code === null) {
          assert.equal(error, null, raw);
          assert.equal(rows.length, 0);
        } else {
          assert.ok(error, `this was allowed: ${attempt.sql}\n${raw}`);
          assert.equal(error.code, attempt.code, raw);
          assert.equal(error.state, attempt.state, raw);
          // MariaDB words its own errors differently. Ours are the same everywhere.
          if (mysql || attempt.state === '45000') assert.equal(error.message, attempt.reply);
        }
        assert.deepEqual(await ask(long + picture), before, 'something changed');
      });
    }
  });

  test('a vote is one signature, one paper for each position and one log entry', async () => {
    const count = `SELECT (SELECT COUNT(*) FROM turnout) AS signatures, (SELECT COUNT(*) FROM ballots) AS papers, last_id AS entries FROM audit_head`;
    const [before] = await ask(count);
    await ask("CALL cast_ballot(5, 2, '[13, 17, 12]')");
    const [after] = await ask(count);
    assert.equal(after.signatures - before.signatures, 1);
    assert.equal(after.papers - before.papers, 3);
    assert.equal(after.entries - before.entries, 1);
    const [entry] = await ask('SELECT actor, event, detail FROM audit_log ORDER BY entry_id DESC LIMIT 1');
    assert.deepEqual(entry, { actor: '011221005', event: 'VOTED', detail: 'Signed the register of election 2' });
  });

  test('two votes by one student at the same moment: one counts', async () => {
    const both = await Promise.all([1, 2].map(() => run("CALL cast_ballot(8, 2, '[14, 17, 19]')")));
    const refused = both.filter((one) => one.error);
    assert.equal(refused.length, 1, both.map((one) => one.raw).join('\n'));
    assert.equal(refused[0].error.message, 'You have already voted in this election');
  });

  test('sixteen students at the same moment: all count', async () => {
    const students = [10, 11, 13, 15, 16, 18, 20, 21, 23, 25, 26, 28, 30, 31, 33, 35];
    const votes = await Promise.all(students.map((id) => run(`CALL cast_ballot(${id}, 2, '[15, 16, 18]')`)));
    for (const vote of votes) assert.equal(vote.error, null, vote.raw);
    const boxes = await ask('SELECT signatures, papers FROM v_box_check WHERE election_id = 2');
    for (const box of boxes) assert.deepEqual(box, { signatures: '47', papers: '47' });
    const [check] = await ask('SELECT written, found, broken, end_matches FROM v_audit_check');
    assert.equal(check.written, check.found);
    assert.deepEqual([check.broken, check.end_matches], ['0', '1']);
  });

  test('officers and students working at the same moment don\'t get in each other\'s way', async () => {
    const work = await Promise.all([
      run('CALL check_student(2, 6)'), run('CALL check_student(2, 67)'), run('CALL check_student(2, 72)'),
      run("CALL register_voter('011231001', 'Mou Ahsan', 'mou@example.edu', 'CSE', '-')"),
      run("CALL register_voter('011231002', 'Rony Dutta', 'rony@example.edu', 'EEE', '-')"),
      run("CALL new_election(2, 'Debate club', '', '2040-01-01 04:00:00', '2040-01-02 04:00:00')"),
      ...[36, 38, 40, 43, 45, 46].map((id) => run(`CALL cast_ballot(${id}, 2, '[13, 17, 19]')`)),
    ]);
    for (const one of work) assert.equal(one.error, null, one.raw);
    const [check] = await ask('SELECT CAST(written AS SIGNED) - found AS missing, broken, end_matches FROM v_audit_check');
    assert.deepEqual(check, { missing: '0', broken: '0', end_matches: '1' });
    assert.equal((await ask("SELECT actor FROM audit_log WHERE event = 'STUDENT CHECKED' AND actor = 'officer'")).length, 3);
  });

  test('a changed log entry shows, even when someone removes the trigger first', async () => {
    await ask(`DROP TRIGGER audit_log_before_update;
               UPDATE audit_log SET actor = 'nobody' WHERE entry_id = 5;`);
    assert.deepEqual(await ask('SELECT entry_id FROM v_audit WHERE NOT intact'), [{ entry_id: '5' }]);
  });

  test('so does a missing one, in the middle or at the end', async () => {
    await ask(`DROP TRIGGER audit_log_before_delete;
               DELETE FROM audit_log WHERE entry_id = 9;`);
    assert.deepEqual(await ask('SELECT entry_id FROM v_audit WHERE NOT intact'), [{ entry_id: '5' }, { entry_id: '10' }]);
    await ask('DELETE FROM audit_log ORDER BY entry_id DESC LIMIT 1');
    const [check] = await ask('SELECT end_matches, CAST(written AS SIGNED) - found AS missing FROM v_audit_check');
    assert.deepEqual(check, { end_matches: '0', missing: '2' });
  });

  test('ready for the next test', startAgain);
});
