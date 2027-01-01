# Contributing

1. Change the numbered files in `sql/`, then run `node tools/join-sql.mjs` to rebuild `sql/install.sql`.
2. If a rule changes, change it in `web/js/engine.js` too. `tests/contract.test.mjs` fails when the two disagree.
3. A new rule needs a line in `web/attempts.json` that tries to break it.
4. Everything has to work on MySQL 8.0 and on MariaDB 10.4, which is what XAMPP installs.

`node --test tests/contract.test.mjs` needs nothing but Node. The README says how to run the other tests.
