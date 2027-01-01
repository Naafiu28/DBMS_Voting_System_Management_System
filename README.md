# BallotGuard

A voting system for student elections, built as a database project. The rules live in **MySQL**: one vote for each student, a secret ballot, no early counting, and a log that shows tampering. The website in front of it is thin PHP that can only call procedures and read views.

**[Open the live page](https://naafiu28.github.io/DBMS_Voting_System_Management_System/)** and borrow a demo student. Sign the register, stamp your papers, drop them in the box, then [try to cheat](https://naafiu28.github.io/DBMS_Voting_System_Management_System/#/cheat).

![Three coloured ballot papers with a violet stamp on each, next to a clear ballot box](docs/papers.webp)

## What the database promises

| Rule | What keeps it |
| --- | --- |
| One vote for each student | Primary key `(election_id, voter_id)` on `turnout` |
| The vote is secret | `turnout` says who voted, `ballots` says what was chosen, and no column joins them |
| A vote counts completely or not at all | One transaction in the procedure `cast_ballot` |
| Voting only between opening and closing | Triggers that read the real clock, so `SET timestamp` doesn't help |
| The box holds what the register says | A trigger refuses any paper that has no signature |
| The ballot paper is the same for everyone | Triggers freeze positions and candidates after publishing |
| No early counting | The view `v_results` has no rows until the election has closed |
| What happened stays written down | Every entry in `audit_log` carries the SHA-256 of the one before it |
| A bug in the website can't leak a vote | Its MySQL account can't read or write any private table |

These hold for someone typing SQL as root, too. [`web/attempts.json`](web/attempts.json) lists 17 ways to cheat with the exact reply from MySQL 8.4, and the tests run all of them.

[docs/DESIGN.md](docs/DESIGN.md) explains the choices, the normal forms, and what the database can't protect against.

![Diagram of the tables](web/img/tables.svg)

## Run it

You need MySQL 8.0 or newer, or MariaDB 10.4 or newer (XAMPP has it), and PHP 8.1 or newer.

```bash
mysql -u root -p < sql/install.sql
php -S localhost:8000 -t web
```

Then open http://localhost:8000.

**With XAMPP:** start Apache and MySQL, import `sql/install.sql` in phpMyAdmin, copy the `web` folder to `htdocs/voting` and open http://localhost/voting.

The installer makes the database `voting_db` with 72 invented students, a finished election and an open one.

| Who | Name | Password |
| --- | --- | --- |
| A student who can vote | `011221005` | `voter123` |
| A student who has voted | `011221001` | `voter123` |
| A student nobody has checked yet | `011221006` | `voter123` |
| The chief officer | `admin` | `admin123` |
| A polling officer | `officer` | `officer123` |

Before you use it for real, leave out `03_history.sql` and `07_demo.sql`, add your own officers, and change the password in `sql/08_accounts.sql` and `web/config.php` (copy it from `config.example.php`).

## The pages

| The count, by hand | The attempts |
| --- | --- |
| ![Results page with tally marks in blue pen](docs/count.webp) | ![A page where SQL statements are refused](docs/cheat.webp) |

Officers have a desk of their own: they check new students, prepare the papers, publish, compare signatures with papers, and read the log.

GitHub Pages can't run MySQL, so the live page uses a copy of the rules in JavaScript ([`web/js/engine.js`](web/js/engine.js)). To keep the copy honest, [one test](tests/contract.test.mjs) sends the same 115 requests to the copy and, through PHP, to a real MySQL server. Every answer has to be equal.

## What is where

```
sql/01_tables.sql       tables, keys and checks
sql/02_functions.sql    the clock, random ids, the log's fingerprint
sql/03_history.sql      demo data and last year's election
sql/04_rules.sql        triggers
sql/05_procedures.sql   everything the website can do
sql/06_views.sql        everything the website can read
sql/07_demo.sql         this year's election, made with the procedures
sql/08_accounts.sql     the website's limited account
sql/install.sql         all of the above in one file, made by tools/join-sql.mjs
web/                    the website: api.php, and plain HTML, CSS and JavaScript
tests/                  database, contract and browser tests
```

## Tests

Every push runs on MySQL 8.4 and 8.0 and on MariaDB 10.4 and 11. The tests install the database, try the 17 attempts as root, let 16 students vote at the same moment, remove triggers and tamper with the log to see that it shows, and walk through the pages in a real browser.

To run them on your own server (they drop and rebuild `voting_db`):

```bash
DB_CLIENT="mysql -uroot -pYOURS" DB_CLIENT_APP="mysql -uballotguard -pballotguard" node --test tests/database.test.mjs
node --test tests/contract.test.mjs
```

## License

[MIT](LICENSE). The typefaces [Besley](web/fonts/OFL-Besley.txt) and [Libre Franklin](web/fonts/OFL-LibreFranklin.txt) are under the SIL Open Font License, and [three.js](web/vendor/three/LICENSE) is under MIT.
