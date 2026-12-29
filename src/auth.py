"""Salted PBKDF2-HMAC-SHA256 password hashing and constant-time verification."""

from __future__ import annotations

import base64
import hashlib
import hmac
import os

_ITERATIONS = 120_000
_ALGORITHM = "sha256"


def hash_password(plain_text: str) -> str:
    """Return a salted PBKDF2 hash encoded as `pbkdf2_sha256$<iters>$<salt>$<digest>`."""
    if not isinstance(plain_text, str) or len(plain_text) < 6:
        raise ValueError("Password must be at least 6 characters long.")
    salt = os.urandom(16)
    digest = hashlib.pbkdf2_hmac(_ALGORITHM, plain_text.encode("utf-8"), salt, _ITERATIONS)
    salt_b64 = base64.b64encode(salt).decode("ascii")
    digest_b64 = base64.b64encode(digest).decode("ascii")
    return f"pbkdf2_sha256${_ITERATIONS}${salt_b64}${digest_b64}"


def verify_password(plain_text: str, stored_hash: str) -> bool:
    """Verify a plaintext password against a stored PBKDF2 hash in constant time."""
    if not plain_text or not stored_hash:
        return False
    try:
        scheme, iter_str, salt_b64, digest_b64 = stored_hash.split("$", 3)
        if scheme != "pbkdf2_sha256":
            return False
        iterations = int(iter_str)
        salt = base64.b64decode(salt_b64.encode("ascii"))
        expected = base64.b64decode(digest_b64.encode("ascii"))
    except (ValueError, TypeError):
        return False
    actual = hashlib.pbkdf2_hmac(_ALGORITHM, plain_text.encode("utf-8"), salt, iterations)
    return hmac.compare_digest(actual, expected)
