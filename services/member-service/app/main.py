"""member-service: sign up, log in, member profile."""
import base64
import hashlib
import hmac
import os
from contextlib import asynccontextmanager
from datetime import datetime, timedelta, timezone

import jwt
from fastapi import Depends, FastAPI, HTTPException
from fastapi.responses import JSONResponse
from prometheus_client import Counter
from psycopg.errors import UniqueViolation
from pydantic import BaseModel, Field

from .common import (
    JWT_ALGORITHM, JWT_SECRET, SERVICE_NAME, current_member_id,
    metrics_endpoint, metrics_middleware, setup_logging,
)
from .db import db_ok, init_db, pool

log = setup_logging()
VERSION = os.getenv("APP_VERSION", "dev")
TOKEN_HOURS = int(os.getenv("TOKEN_HOURS", "12"))

SIGNUPS = Counter("fitops_member_signups_total", "New member registrations")
LOGINS = Counter("fitops_member_logins_total", "Login attempts", ["result"])


@asynccontextmanager
async def lifespan(app):
    init_db()
    log.info(f"{SERVICE_NAME} {VERSION} started")
    yield
    pool.close()
    log.info("shut down cleanly")


app = FastAPI(title="member-service", lifespan=lifespan)
app.middleware("http")(metrics_middleware)


# ---------- password hashing (standard library scrypt, no extra package) ----------
def hash_password(password: str) -> str:
    salt = os.urandom(16)
    digest = hashlib.scrypt(password.encode(), salt=salt, n=2**14, r=8, p=1)
    return base64.b64encode(salt + digest).decode()


def verify_password(password: str, stored: str) -> bool:
    raw = base64.b64decode(stored)
    salt, digest = raw[:16], raw[16:]
    check = hashlib.scrypt(password.encode(), salt=salt, n=2**14, r=8, p=1)
    return hmac.compare_digest(check, digest)


def make_token(member_id: int) -> str:
    payload = {
        "sub": str(member_id),
        "exp": datetime.now(timezone.utc) + timedelta(hours=TOKEN_HOURS),
    }
    return jwt.encode(payload, JWT_SECRET, algorithm=JWT_ALGORITHM)


# ---------- request bodies ----------
class RegisterIn(BaseModel):
    name: str = Field(min_length=2, max_length=100)
    email: str = Field(pattern=r"^[^@\s]+@[^@\s]+\.[^@\s]+$", max_length=200)
    phone: str | None = Field(default=None, max_length=30)
    password: str = Field(min_length=6, max_length=100)


class LoginIn(BaseModel):
    email: str
    password: str


PUBLIC_FIELDS = "id, name, email, phone, created_at"


# ---------- endpoints ----------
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


@app.post("/api/auth/register", status_code=201)
def register(body: RegisterIn):
    try:
        with pool.connection() as conn:
            member = conn.execute(
                f"INSERT INTO members (name, email, phone, password_hash) "
                f"VALUES (%s, %s, %s, %s) RETURNING {PUBLIC_FIELDS}",
                (body.name, body.email.lower(), body.phone, hash_password(body.password)),
            ).fetchone()
    except UniqueViolation:
        raise HTTPException(status_code=409, detail="email already registered")
    SIGNUPS.inc()
    log.info(f"member {member['id']} registered")
    return {"member": member, "access_token": make_token(member["id"])}


@app.post("/api/auth/login")
def login(body: LoginIn):
    with pool.connection() as conn:
        row = conn.execute(
            "SELECT id, password_hash FROM members WHERE email = %s", (body.email.lower(),)
        ).fetchone()
    if not row or not verify_password(body.password, row["password_hash"]):
        LOGINS.labels("failed").inc()
        raise HTTPException(status_code=401, detail="wrong email or password")
    LOGINS.labels("ok").inc()
    return {"access_token": make_token(row["id"])}


@app.get("/api/members/me")
def me(member_id: int = Depends(current_member_id)):
    with pool.connection() as conn:
        member = conn.execute(
            f"SELECT {PUBLIC_FIELDS} FROM members WHERE id = %s", (member_id,)
        ).fetchone()
    if not member:
        raise HTTPException(status_code=404, detail="member not found")
    return member
