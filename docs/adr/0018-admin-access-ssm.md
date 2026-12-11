# DR-18 · Admin access to PROD through SSM Session Manager

**Status:** Accepted · Fri 11 Dec 2026

**Problem.** I need a root shell on the PROD server to check k3s, Flux and the pods, without opening anything to the internet that customers do not need.

**Options.**

| Option | Pros | Cons |
| --- | --- | --- |
| **SSM Session Manager** (chosen) | No inbound port, no SSH key; the agent calls out to AWS; access checked by IAM and recorded by AWS | Needs the Session Manager plugin on the laptop; the agent takes 2–3 min after a start |
| SSH on port 22 from the office IP | Familiar | An open port and a key to protect and rotate; breaks when the IP changes |
| SSH on port 22 from anywhere | Works everywhere | Constant attacks on the port; against "nothing public that does not have to be" |
| No shell at all (only Flux) | Smallest attack surface | No way to diagnose a broken boot |

**Decision.** The node role has `AmazonSSMManagedInstanceCore`; I connect with `scripts/prod-shell.sh` (`aws ssm start-session`, server found by its Name tag), then `sudo -i`. The security group opens only port 80.

**Why.** It gives full admin access with no open port and no key.

**Consequences.** `ssm:SendCommand` is not used (likely blocked by the academy policy). The kubeconfig never leaves the server.
