"""notification-service: background worker that reads events from a Redis stream
and "sends" notifications (logs them and stores the last 50 per member)."""
import asyncio
import json
import os
import socket
from contextlib import asynccontextmanager
from datetime import datetime, timezone

import redis.asyncio as redis
from fastapi import Depends, FastAPI
from fastapi.responses import JSONResponse
from prometheus_client import Counter, Gauge

from .common import (
    SERVICE_NAME, current_member_id, metrics_endpoint, metrics_middleware, setup_logging,
)

log = setup_logging()
VERSION = os.getenv("APP_VERSION", "dev")

STREAM = os.getenv("EVENT_STREAM", "fitops-events")
GROUP = "notification-service"
# every replica needs its own consumer name; in Kubernetes HOSTNAME is the pod name
CONSUMER = os.getenv("HOSTNAME", socket.gethostname())
KEEP_PER_MEMBER = 50

r = redis.from_url(os.getenv("REDIS_URL", "redis://localhost:6379/0"),
                   decode_responses=True, socket_timeout=10, socket_connect_timeout=2)

SENT = Counter("fitops_notifications_sent_total", "Notifications sent", ["type"])
FAILED = Counter("fitops_notifications_failed_total", "Events that failed to process")
CONSUMER_UP = Gauge("fitops_notification_consumer_up", "1 while the consumer loop is healthy")


async def ensure_group():
    try:
        # mkstream: create the stream if no event was ever published
        await r.xgroup_create(STREAM, GROUP, id="0", mkstream=True)
        log.info(f"created consumer group {GROUP}")
    except redis.ResponseError as exc:
        if "BUSYGROUP" not in str(exc):  # BUSYGROUP = group already exists
            raise


async def handle(msg_id: str, data: dict):
    # At-least-once delivery: the same event can arrive twice after a crash.
    # This key makes sure each event is only sent once.
    if not await r.set(f"notified:{msg_id}", 1, nx=True, ex=86400):
        await r.xack(STREAM, GROUP, msg_id)
        return
    member_id = data.get("member_id", "unknown")
    note = {
        "type": data.get("type", "unknown"),
        "message": data.get("message", ""),
        "sent_at": datetime.now(timezone.utc).isoformat(),
    }
    log.info(f"sending notification to member {member_id}: {note['type']}")  # the "email"
    key = f"notifications:{member_id}"
    await r.lpush(key, json.dumps(note))
    await r.ltrim(key, 0, KEEP_PER_MEMBER - 1)
    await r.xack(STREAM, GROUP, msg_id)  # ack only after the work is done
    SENT.labels(note["type"]).inc()


async def consume():
    while True:
        try:
            await ensure_group()
            CONSUMER_UP.set(1)
            while True:
                # 1. take over events stuck with a dead consumer (e.g. a deleted pod)
                _, claimed, _ = await r.xautoclaim(STREAM, GROUP, CONSUMER,
                                                   min_idle_time=60_000, count=10)
                # 2. read new events, waiting up to 5 s
                batches = await r.xreadgroup(GROUP, CONSUMER, {STREAM: ">"},
                                             count=10, block=5000)
                new = [m for _, msgs in batches for m in msgs]
                for msg_id, data in claimed + new:
                    try:
                        await handle(msg_id, data)
                    except redis.RedisError:
                        raise
                    except Exception:
                        FAILED.inc()
                        log.exception(f"could not process event {msg_id}")
        except asyncio.CancelledError:
            raise
        except Exception as exc:  # Redis down or restarted: wait and start again
            CONSUMER_UP.set(0)
            log.error(f"consumer error, retrying in 2 s: {exc}")
            await asyncio.sleep(2)


@asynccontextmanager
async def lifespan(app):
    task = asyncio.create_task(consume())
    log.info(f"{SERVICE_NAME} {VERSION} started as consumer {CONSUMER}")
    yield
    task.cancel()
    await r.aclose()
    log.info("shut down cleanly")


app = FastAPI(title="notification-service", lifespan=lifespan)
app.middleware("http")(metrics_middleware)


@app.get("/healthz")
async def healthz():
    return {"status": "ok"}


@app.get("/readyz")
async def readyz():
    try:
        await r.ping()
        return {"status": "ready"}
    except Exception:
        return JSONResponse({"status": "redis unavailable"}, status_code=503)


@app.get("/metrics")
def metrics():
    return metrics_endpoint()


@app.get("/version")
def version():
    return {"service": SERVICE_NAME, "version": VERSION}


@app.get("/api/notifications/me")
async def my_notifications(member_id: int = Depends(current_member_id)):
    items = await r.lrange(f"notifications:{member_id}", 0, KEEP_PER_MEMBER - 1)
    return [json.loads(i) for i in items]
