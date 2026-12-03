# DR-15 · Network without NAT gateway or Elastic IP

**Status:** Accepted · Wed 2 Dec 2026

**Problem.** NAT gateways, Elastic IPs and load balancers are not allowed. The server still needs internet access and members need to reach it.

**Options.**

| Option | Pros | Cons |
| --- | --- | --- |
| **Public subnet, port 80 only, IP looked up by tag** (chosen) | Free; allowed; no manual input after restarts or rebuilds | Address changes daily; no HTTPS |
| Private subnet + NAT gateway | Server not directly reachable | Not allowed; paid per hour |
| Elastic IP | Fixed address | Not allowed |
| Hard-code the IP or instance ID | Simple | Breaks every morning and after every rebuild |

**Decision.** One public subnet with an internet gateway (free). The server gets a public IPv4 at each start; inbound is TCP 80 only, administration through Systems Manager. The address changes every morning, so nothing depends on it: after `terraform apply` it is printed by `terraform output prod_url`; at any other time `scripts/prod-url.sh` finds the running instance **by tag**. The probe Lambda also finds it by tag. Nothing inside the system uses the public IP.

**Why.** Meets the rules at no extra cost; no fixed IP or instance ID hard-coded anywhere, so rebuilds and daily restarts need no manual input.

**Consequences.** The demo starts with `scripts/prod-url.sh`. No HTTPS (no domain or certificate allowed). An S3 gateway endpoint (free) is under consideration.
