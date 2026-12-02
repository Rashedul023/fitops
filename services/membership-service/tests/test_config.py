"""The service must refuse to start without a proper JWT_SECRET."""
import pytest

from app.common import require_secret


def test_missing_secret_is_refused(monkeypatch):
    monkeypatch.delenv("JWT_SECRET", raising=False)
    with pytest.raises(RuntimeError, match="JWT_SECRET"):
        require_secret()


def test_short_secret_is_refused(monkeypatch):
    monkeypatch.setenv("JWT_SECRET", "too-short")
    with pytest.raises(RuntimeError, match="JWT_SECRET"):
        require_secret()


def test_long_secret_is_accepted(monkeypatch):
    monkeypatch.setenv("JWT_SECRET", "x" * 32)
    assert require_secret() == "x" * 32