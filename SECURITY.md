# Security Policy

## Reporting a Vulnerability
Please report potential vulnerabilities (SQL injection, auth bypass, ballot secrecy issues) privately via GitHub Security Advisories.

## Built-in Protections
- Passwords hashed with salted **PBKDF2-HMAC-SHA256** (120,000 iterations) and verified with `hmac.compare_digest`.
- All SQL statements use bound parameters (`?`).
- Privacy-preserving audit trigger logs ballot events **without** storing the chosen `candidate_id`.
- `.env.example` documents credentials without committing secrets.
