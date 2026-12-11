#!/usr/bin/env python3
"""FitOps data generator (#660657, MH-8).

Creates realistic gym activity through the REAL public API, exactly like customers:
sign-up -> (often) buy a membership -> (often) book a class.
It goes through the frontend's nginx (/api/...), so every request also passes the
same routing, validation, metrics and events as real traffic.

Settings (environment): BASE_URL, MIN_SIGNUPS, MAX_SIGNUPS, BUY_RATE, BOOK_RATE.
Uses only the Python standard library. Never prints passwords or tokens.
"""
import json
import os
import random
import secrets
import sys
import time
import urllib.error
import urllib.request

BASE_URL = os.environ.get("BASE_URL", "http://frontend:8080").rstrip("/")
MIN_SIGNUPS = int(os.environ.get("MIN_SIGNUPS", "2"))
MAX_SIGNUPS = int(os.environ.get("MAX_SIGNUPS", "6"))
BUY_RATE = float(os.environ.get("BUY_RATE", "0.7"))     # share of new members who buy a plan
BOOK_RATE = float(os.environ.get("BOOK_RATE", "0.8"))   # share of buyers who book a class
VERSION = os.environ.get("APP_VERSION", "dev")

FIRST = ["Rahim", "Karim", "Nusrat", "Farhana", "Tanvir", "Sadia", "Arif", "Mitu", "Rafi",
         "Tasnim", "Imran", "Jannat", "Sakib", "Ayesha", "Hasan", "Lamia", "Fahim", "Sumaiya"]
LAST = ["Ahmed", "Hossain", "Islam", "Rahman", "Khan", "Chowdhury", "Akter", "Uddin", "Sarkar"]
PLAN_WEIGHTS = {"monthly": 6, "quarterly": 3, "yearly": 1}   # most people start small


def log(message, **fields):
    print(json.dumps({"time": time.strftime("%Y-%m-%dT%H:%M:%S%z"), "service": "generator",
                      "message": message, **fields}), flush=True)


def call(method, path, body=None, token=None):
    """One HTTP call. Returns (status, json-or-None). Retries once on 5xx or network error."""
    data = json.dumps(body).encode() if body is not None else None
    headers = {"Content-Type": "application/json"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    for attempt in (1, 2):
        req = urllib.request.Request(BASE_URL + path, data=data, headers=headers, method=method)
        try:
            with urllib.request.urlopen(req, timeout=10) as resp:
                raw = resp.read()
                return resp.status, (json.loads(raw) if raw else None)
        except urllib.error.HTTPError as err:
            if err.code < 500 or attempt == 2:
                try:
                    return err.code, json.loads(err.read() or b"null")
                except ValueError:
                    return err.code, None
        except (urllib.error.URLError, TimeoutError) as err:
            if attempt == 2:
                log("request failed", path=path, error=str(err))
                return 0, None
        time.sleep(2)
    return 0, None


def pick_plan(plans):
    weights = [PLAN_WEIGHTS.get(p.get("code"), 1) for p in plans]
    return random.choices(plans, weights=weights, k=1)[0]


def main():
    status, plans = call("GET", "/api/plans")
    if status != 200 or not plans:
        log("cannot read plans, is FitOps up?", status=status)
        return 1

    counts = {"signups": 0, "payments": 0, "bookings": 0, "errors": 0}
    for _ in range(random.randint(MIN_SIGNUPS, MAX_SIGNUPS)):
        first, last = random.choice(FIRST), random.choice(LAST)
        email = f"{first}.{last}.{secrets.token_hex(3)}@example.com".lower()
        status, body = call("POST", "/api/auth/register", {
            "name": f"{first} {last}", "email": email,
            "phone": f"+8801{random.randint(300000000, 999999999)}",
            "password": secrets.token_urlsafe(12),
        })
        if status != 201:
            counts["errors"] += 1
            log("sign-up failed", status=status)
            continue
        counts["signups"] += 1
        token = body["access_token"]

        if random.random() >= BUY_RATE:
            continue
        plan = pick_plan(plans)
        status, _ = call("POST", "/api/subscriptions", {"plan_id": plan["id"]}, token)
        if status != 201:
            counts["errors"] += 1
            log("payment failed", status=status, plan=plan.get("code"))
            continue
        counts["payments"] += 1

        if random.random() >= BOOK_RATE:
            continue
        status, sessions = call("GET", "/api/classes/sessions")
        free = [s for s in (sessions or []) if int(s.get("spots_left") or 0) > 0] if status == 200 else []  # pg sends counts as text
        for session in random.sample(free, k=min(len(free), random.randint(1, 2))):
            status, _ = call("POST", f"/api/classes/sessions/{session['id']}/book", {}, token)
            if status in (200, 201):
                counts["bookings"] += 1
            elif status != 409:          # 409 = full or already booked: normal, not an error
                counts["errors"] += 1
                log("booking failed", status=status, session=session["id"])

    log("run finished", version=VERSION, base_url=BASE_URL, **counts)
    return 0 if counts["signups"] > 0 else 1   # a run with no sign-up at all is a failed run


if __name__ == "__main__":
    sys.exit(main())
