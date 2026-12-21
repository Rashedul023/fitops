"""Unit tests for the parts of the export that decide what leaves PROD (no database needed)."""
import datetime as dt
import json
from decimal import Decimal

import pytest

import exporter as ex

UTC = dt.timezone.utc


def test_run_date_defaults_to_today_in_dhaka():
    # 20:00 UTC on 21 Dec is already 22 Dec in Dhaka (UTC+6)
    now = dt.datetime(2026, 12, 21, 20, 0, tzinfo=UTC)
    assert ex.run_date_from_env(None, now) == "2026-12-22"


@pytest.mark.parametrize("bad", ["21-12-2026", "2026-02-30", "today"])
def test_run_date_rejects_bad_values(bad):
    with pytest.raises(ValueError):
        ex.run_date_from_env(bad)


def test_first_export_has_no_lower_bound():
    assert ex.lower_bound(None, "2026-12-21") is None


def test_next_day_starts_where_the_last_export_stopped():
    state = {"last_run_date": "2026-12-21", "lower": "A", "upper": "B"}
    assert ex.lower_bound(state, "2026-12-22") == "B"


def test_same_day_again_redoes_the_whole_day():
    state = {"last_run_date": "2026-12-21", "lower": "A", "upper": "B"}
    assert ex.lower_bound(state, "2026-12-21") == "A"


def test_values_become_json_safe():
    ts = dt.datetime(2026, 12, 21, 18, 30, tzinfo=dt.timezone(dt.timedelta(hours=6)))
    assert ex.to_json_value(ts) == "2026-12-21T12:30:00+00:00"     # always UTC
    assert ex.to_json_value(dt.date(2026, 12, 21)) == "2026-12-21"
    assert ex.to_json_value(Decimal("2500.00")) == "2500.00"         # money stays exact text


def test_jsonl_has_one_object_per_line():
    body = ex.to_jsonl(["id", "amount"], [(1, Decimal("1.50")), (2, Decimal("0"))])
    lines = body.decode().splitlines()
    assert [json.loads(l) for l in lines] == [{"id": 1, "amount": "1.50"}, {"id": 2, "amount": "0"}]
    assert ex.to_jsonl(["id"], []) == b""                            # empty day: empty file


def test_payment_totals_by_status():
    cols = ["id", "amount", "status"]
    rows = [(1, Decimal("2500.00"), "succeeded"), (2, Decimal("6500.00"), "succeeded"),
            (3, Decimal("2500.00"), "failed")]
    assert ex.payment_totals(cols, rows) == {
        "failed": {"count": 1, "amount": "2500.00"},
        "succeeded": {"count": 2, "amount": "9000.00"},
    }


def test_members_never_leave_with_personal_data():
    members = next(t for t in ex.TABLES if t[1] == "members")
    assert members[2] == ["id", "created_at", "updated_at"]


def test_file_layout():
    assert ex.file_key("payments", "2026-12-21") == "payments/date=2026-12-21/payments.jsonl"
    assert ex.manifest_key("2026-12-21") == "_manifests/date=2026-12-21/_manifest.json"


def test_upload_creates_the_folder_before_the_file(monkeypatch):
    """A new day's folder does not exist yet in the volume: it must be created first."""
    calls = []
    dbx = ex.Databricks("dbc-x.cloud.databricks.com", "t", "/Volumes/workspace/fitops_raw/landing/")
    monkeypatch.setattr(dbx, "_call", lambda method, path, body=None, content_type=None: calls.append((method, path)) or {})
    dbx.upload("payments/date=2026-12-21/payments.jsonl", b"{}\n")
    assert calls == [
        ("PUT", "/api/2.0/fs/directories/Volumes/workspace/fitops_raw/landing/payments/date%3D2026-12-21"),
        ("PUT", "/api/2.0/fs/files/Volumes/workspace/fitops_raw/landing/payments/date%3D2026-12-21/payments.jsonl?overwrite=true"),
    ]
