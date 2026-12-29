# Contributing

Contributions to **BallotGuard — DBMS Voting System Management System** are welcome!

## Guidelines
1. Keep database changes synchronized across `sql/schema_mysql.sql`, `sql/schema_postgresql.sql`, and `sql/schema_sqlite.sql`.
2. Use parameterized queries everywhere and wrap multi-step writes in `transaction(conn)`.
3. Never commit plaintext passwords, `.env` files, or `.db` runtime artifacts.
4. Run `pytest tests -v` before opening a pull request.
