"""Unit tests that need no Redis."""
from fastapi.testclient import TestClient

from app.main import app

client = TestClient(app)


def test_healthz():
    assert client.get("/healthz").json() == {"status": "ok"}


def test_metrics_exposed():
    res = client.get("/metrics")
    assert res.status_code == 200
    assert "fitops_notifications_sent_total" in res.text


def test_notifications_require_token():
    assert client.get("/api/notifications/me").status_code == 401
