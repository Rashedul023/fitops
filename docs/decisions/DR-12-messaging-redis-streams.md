# DR-12 · Messaging: Redis Streams with a consumer group

**Status:** Accepted · Wed 2 Dec 2026

**Problem.** Payments and bookings must trigger notifications in the background, reliably, without losing or duplicating messages.

**Options.**

| Option | Extra memory | Pros | Cons |
| --- | --- | --- | --- |
| **Redis Streams + consumer group** (chosen) | ~0 | Already running; ack, redelivery after a crash, no duplicates | Fewer routing features |
| RabbitMQ | +150–250 MB | Rich routing, dead-letter queues | Another stateful service to back up, monitor and recover |
| Kafka | 1 GB+ | Huge throughput, replay | Far too heavy for 4 GB |

**Decision.** Events go to the `fitops-events` stream. notification-service reads it through a consumer group, acknowledges each event after handling it (`XACK`), claims events left by a crashed pod (`XAUTOCLAIM`) and skips duplicates with a `notified:<id>` key. Redis keeps an append-only file.

**Why.** Covers queueing, acknowledgement, redelivery and no duplicates at almost no extra memory, for one stream and one consumer.

**Consequences.** Redis is not backed up; losing it loses only in-flight notifications.
