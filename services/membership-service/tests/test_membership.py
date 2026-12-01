"""Unit tests that need no database or Redis."""
from fastapi.testclient import TestClient

from app import events
from app.main import app

client = TestClient(app)


def test_healthz():
    assert client.get("/healthz").json() == {"status": "ok"}


def test_metrics_exposed():
    res = client.get("/metrics")
    assert res.status_code == 200
    assert "fitops_payments_total" in res.text


def test_subscribe_requires_token():
    assert client.post("/api/subscriptions", json={"plan_id": 1}).status_code == 401


def test_publish_does_not_raise_when_redis_is_down(monkeypatch):
    import redis

    def broken(*args, **kwargs):
        raise redis.ConnectionError("down")

    monkeypatch.setattr(events.r, "xadd", broken)
    assert events.publish("payment.succeeded", 1, "hi") is False
