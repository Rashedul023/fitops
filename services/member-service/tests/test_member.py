"""Unit tests that need no database (the pipeline runs them before any deploy)."""
import jwt
from fastapi.testclient import TestClient

from app.common import JWT_ALGORITHM, JWT_SECRET
from app.main import app, hash_password, make_token, verify_password

# TestClient without "with" does not run startup, so no database is needed
client = TestClient(app)


def test_healthz():
    assert client.get("/healthz").json() == {"status": "ok"}


def test_metrics_exposed():
    res = client.get("/metrics")
    assert res.status_code == 200
    assert "fitops_member_signups_total" in res.text


def test_password_hash_roundtrip():
    stored = hash_password("secret123")
    assert verify_password("secret123", stored)
    assert not verify_password("wrong", stored)


def test_token_contains_member_id():
    payload = jwt.decode(make_token(42), JWT_SECRET, algorithms=[JWT_ALGORITHM])
    assert payload["sub"] == "42"


def test_register_rejects_bad_email():
    res = client.post("/api/auth/register",
                      json={"name": "Ann", "email": "not-an-email", "password": "secret123"})
    assert res.status_code == 422


def test_me_requires_token():
    assert client.get("/api/members/me").status_code == 401
