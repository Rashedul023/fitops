"""membership-service: plans, subscriptions and (demo) payments."""
import os
from contextlib import asynccontextmanager
from datetime import date, timedelta

from fastapi import Depends, FastAPI, HTTPException
from fastapi.responses import JSONResponse
from prometheus_client import Counter
from pydantic import BaseModel

from .common import (
    SERVICE_NAME, current_member_id, metrics_endpoint, metrics_middleware, setup_logging,
)
from .db import db_ok, init_db, pool
from .events import publish

log = setup_logging()
VERSION = os.getenv("APP_VERSION", "dev")

PAYMENTS = Counter("fitops_payments_total", "Payments taken", ["plan", "status"])
REVENUE = Counter("fitops_revenue_bdt_total", "Revenue in BDT", ["plan"])
EVENTS_FAILED = Counter("fitops_events_publish_failed_total", "Events not published")


@asynccontextmanager
async def lifespan(app):
    init_db()
    log.info(f"{SERVICE_NAME} {VERSION} started")
    yield
    pool.close()
    log.info("shut down cleanly")


app = FastAPI(title="membership-service", lifespan=lifespan)
app.middleware("http")(metrics_middleware)


class SubscribeIn(BaseModel):
    plan_id: int


@app.get("/healthz")
def healthz():
    return {"status": "ok"}


@app.get("/readyz")
def readyz():
    if not db_ok():
        return JSONResponse({"status": "database unavailable"}, status_code=503)
    return {"status": "ready"}


@app.get("/metrics")
def metrics():
    return metrics_endpoint()


@app.get("/version")
def version():
    return {"service": SERVICE_NAME, "version": VERSION}


@app.get("/api/plans")
def list_plans():
    with pool.connection() as conn:
        return conn.execute("SELECT * FROM plans ORDER BY duration_days").fetchall()


@app.post("/api/subscriptions", status_code=201)
def subscribe(body: SubscribeIn, member_id: int = Depends(current_member_id)):
    # payment + subscription are saved in one transaction: both or neither
    with pool.connection() as conn, conn.transaction():
        plan = conn.execute("SELECT * FROM plans WHERE id = %s", (body.plan_id,)).fetchone()
        if not plan:
            raise HTTPException(status_code=404, detail="plan not found")

        # buying while still active extends the current membership
        last_end = conn.execute(
            "SELECT max(end_date) AS d FROM subscriptions WHERE member_id = %s",
            (member_id,),
        ).fetchone()["d"]
        start = max(date.today(), last_end + timedelta(days=1)) if last_end else date.today()
        end = start + timedelta(days=plan["duration_days"] - 1)

        sub = conn.execute(
            "INSERT INTO subscriptions (member_id, plan_id, start_date, end_date) "
            "VALUES (%s, %s, %s, %s) RETURNING *",
            (member_id, plan["id"], start, end),
        ).fetchone()
        payment = conn.execute(
            "INSERT INTO payments (member_id, subscription_id, amount, currency, status) "
            "VALUES (%s, %s, %s, %s, 'succeeded') RETURNING *",
            (member_id, sub["id"], plan["price"], plan["currency"]),
        ).fetchone()

    PAYMENTS.labels(plan["code"], "succeeded").inc()
    REVENUE.labels(plan["code"]).inc(float(plan["price"]))
    log.info(f"member {member_id} bought {plan['code']} (payment {payment['id']})")

    def nice(d):  # 1 Dec 2026
        return f"{d.day} {d:%b %Y}"

    if not publish("payment.succeeded", member_id,
                   f"Payment of {plan['price']:,.0f} {plan['currency']} received. "
                   f"Your {plan['name']} membership runs {nice(start)} to {nice(end)}."):
        EVENTS_FAILED.inc()
    return {"subscription": sub, "payment": payment}


@app.get("/api/subscriptions/me")
def my_subscriptions(member_id: int = Depends(current_member_id)):
    with pool.connection() as conn:
        return conn.execute(
            "SELECT s.*, p.name AS plan_name FROM subscriptions s "
            "JOIN plans p ON p.id = s.plan_id WHERE s.member_id = %s "
            "ORDER BY s.start_date DESC",
            (member_id,),
        ).fetchall()


# Internal: called by class-service before a booking.
# It lives under /internal, which nginx does not route, so the public cannot reach it.
@app.get("/internal/members/{member_id}/active")
def is_active(member_id: int):
    with pool.connection() as conn:
        row = conn.execute(
            "SELECT s.end_date, p.name AS plan_name FROM subscriptions s "
            "JOIN plans p ON p.id = s.plan_id WHERE s.member_id = %s "
            "AND current_date BETWEEN s.start_date AND s.end_date "
            "ORDER BY s.end_date DESC LIMIT 1",
            (member_id,),
        ).fetchone()
    if not row:
        return {"member_id": member_id, "active": False}
    return {"member_id": member_id, "active": True,
            "plan": row["plan_name"], "ends_on": row["end_date"]}
