"""Shared helpers: JSON logging, Prometheus metrics middleware, JWT auth.

The same small file is copied into every FastAPI service on purpose:
each service builds on its own and has no shared library to version.
"""
import json
import logging
import os
import sys
import time
from datetime import datetime, timezone

import jwt
from fastapi import Header, HTTPException, Request
from prometheus_client import (
    CONTENT_TYPE_LATEST, Counter, Histogram, disable_created_metrics, generate_latest,
)
from starlette.responses import Response

SERVICE_NAME = os.getenv("SERVICE_NAME", "unknown-service")
def require_secret() -> str:
    """JWT_SECRET must come from the environment: no default value in code.
    Called at import, so the service refuses to start without it."""
    secret = os.getenv("JWT_SECRET", "")
    if len(secret) < 32:
        raise RuntimeError("JWT_SECRET is missing or shorter than 32 characters; set it in the environment")
    return secret

JWT_SECRET = require_secret()

JWT_ALGORITHM = "HS256"


# ---------- logging: one JSON object per line on stdout ----------
class JsonFormatter(logging.Formatter):
    def format(self, record):
        entry = {
            "time": datetime.now(timezone.utc).isoformat(),
            "level": record.levelname,
            "service": SERVICE_NAME,
            "message": record.getMessage(),
        }
        if record.exc_info:
            entry["error"] = self.formatException(record.exc_info)
        return json.dumps(entry)


def setup_logging():
    handler = logging.StreamHandler(sys.stdout)
    handler.setFormatter(JsonFormatter())
    root = logging.getLogger()
    root.handlers = [handler]
    root.setLevel(os.getenv("LOG_LEVEL", "INFO"))
    # uvicorn's startup/shutdown messages in the same JSON format
    for name in ("uvicorn", "uvicorn.error"):
        logging.getLogger(name).handlers = [handler]
        logging.getLogger(name).propagate = False
    # uvicorn's own access log duplicates our request log
    logging.getLogger("uvicorn.access").disabled = True
    return logging.getLogger(SERVICE_NAME)


# ---------- metrics ----------
disable_created_metrics()  # drop the extra *_created series, keep output clean
REQUESTS = Counter(
    "http_requests_total", "HTTP requests", ["service", "method", "path", "status"]
)
LATENCY = Histogram(
    "http_request_duration_seconds", "HTTP request latency", ["service", "method", "path"]
)


async def metrics_middleware(request: Request, call_next):
    start = time.perf_counter()
    status = 500
    try:
        response = await call_next(request)
        status = response.status_code
        return response
    finally:
        # use the route template (/api/members/{id}) not the raw URL,
        # so each member id does not create a new time series
        route = request.scope.get("route")
        path = route.path if route else "unmatched"
        if path not in ("/metrics", "/healthz", "/readyz"):
            elapsed = time.perf_counter() - start
            REQUESTS.labels(SERVICE_NAME, request.method, path, str(status)).inc()
            LATENCY.labels(SERVICE_NAME, request.method, path).observe(elapsed)
            logging.getLogger(SERVICE_NAME).info(
                f"{request.method} {request.url.path} {status} {elapsed * 1000:.1f}ms"
            )


def metrics_endpoint():
    return Response(generate_latest(), media_type=CONTENT_TYPE_LATEST)


# ---------- auth ----------
def current_member_id(authorization: str = Header(default="")) -> int:
    """Read 'Authorization: Bearer <token>' and return the member id inside it."""
    if not authorization.startswith("Bearer "):
        raise HTTPException(status_code=401, detail="missing token")
    try:
        payload = jwt.decode(authorization[7:], JWT_SECRET, algorithms=[JWT_ALGORITHM])
        return int(payload["sub"])
    except (jwt.PyJWTError, KeyError, ValueError):
        raise HTTPException(status_code=401, detail="invalid token")
