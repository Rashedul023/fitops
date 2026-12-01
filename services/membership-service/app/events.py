"""Publish events to the Redis stream that notification-service reads."""
import logging
import os

import redis

log = logging.getLogger(__name__)

STREAM = os.getenv("EVENT_STREAM", "fitops-events")
r = redis.Redis.from_url(os.getenv("REDIS_URL", "redis://localhost:6379/0"),
                         socket_timeout=2, socket_connect_timeout=2)


def publish(event_type: str, member_id: int, message: str) -> bool:
    """Best effort: a payment must not fail just because Redis is down.
    Returns False when the event could not be published (it is logged)."""
    try:
        r.xadd(STREAM, {"type": event_type, "member_id": str(member_id), "message": message},
               maxlen=10000, approximate=True)
        return True
    except redis.RedisError as exc:
        log.error(f"could not publish {event_type} for member {member_id}: {exc}")
        return False
