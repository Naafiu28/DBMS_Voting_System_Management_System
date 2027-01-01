# Security

Please report a problem privately: **Security > Report a vulnerability** on the GitHub page of this project.

What the project does to protect an election, and what it can't protect against, is in [docs/DESIGN.md](docs/DESIGN.md).

For the website:

- Passwords are stored as bcrypt hashes. Five wrong passwords lock an account for 15 minutes.
- Every value goes to MySQL as a bound parameter.
- The session cookie is `HttpOnly` and `SameSite=Strict`, changes at sign-in, and ends after 20 idle minutes.
- Requests that change something need a header that other sites can't send.
- The MySQL account in `web/config.php` can only call procedures and read views.

The demo passwords are public. Change them before any real use.
