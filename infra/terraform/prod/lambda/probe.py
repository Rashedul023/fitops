"""FitOps external availability probe (#660679, DR-13).

Runs in AWS Lambda every 5 minutes in service hours (EventBridge Scheduler, probe.tf).
1. Finds the PROD server by its tags (the public IP changes every morning).
2. Calls the site and one API path from outside, like a customer.
3. Writes the result to CloudWatch (namespace FitOps/Probe):
     Up (1 = answered, 0 = down) per Check = site | api | all, and LatencyMs for Check = all.
The alarm in probe.tf watches Up for Check = all.
No secrets: it only reads public pages.
"""
import datetime
import os
import time
import urllib.error
import urllib.request

import boto3

NAMESPACE = os.environ.get("NAMESPACE", "FitOps/Probe")
INSTANCE_NAME = os.environ["INSTANCE_NAME"]          # trainee-30251-fitops-ec2-app-01
OWNER = os.environ["OWNER"]                          # trainee-30251
API_PATH = os.environ.get("API_PATH", "/api/classes/sessions")
SERVICE_END = os.environ.get("SERVICE_END", "19:25")  # Dhaka time; the server stops at 19:30
TIMEOUT = float(os.environ.get("TIMEOUT_SECONDS", "8"))

DHAKA = datetime.timezone(datetime.timedelta(hours=6))  # no daylight saving in Bangladesh

ec2 = boto3.client("ec2")
cloudwatch = boto3.client("cloudwatch")


def find_server():
    """Return (state, public_ip) of the PROD server, or (None, None) if not found."""
    resp = ec2.describe_instances(
        Filters=[
            {"Name": "tag:Name", "Values": [INSTANCE_NAME]},
            {"Name": "tag:Owner", "Values": [OWNER]},
            {"Name": "instance-state-name", "Values": ["pending", "running", "stopping", "stopped"]},
        ]
    )
    for reservation in resp["Reservations"]:
        for inst in reservation["Instances"]:
            return inst["State"]["Name"], inst.get("PublicIpAddress")
    return None, None


def check(url, ok_below):
    """GET url. Up when the HTTP status is below ok_below. Returns (up, latency_ms, detail)."""
    start = time.monotonic()
    try:
        req = urllib.request.Request(url, headers={"User-Agent": "fitops-probe/1.0"})
        with urllib.request.urlopen(req, timeout=TIMEOUT) as resp:
            status = resp.status
    except urllib.error.HTTPError as err:   # 4xx/5xx still means the server answered
        status = err.code
    except Exception as err:                # timeout, refused, DNS ...
        return 0, (time.monotonic() - start) * 1000, f"error {type(err).__name__}: {err}"
    latency = (time.monotonic() - start) * 1000
    return (1 if status < ok_below else 0), latency, f"HTTP {status}"


def metric(name, check_name, value, unit):
    return {"MetricName": name, "Dimensions": [{"Name": "Check", "Value": check_name}],
            "Value": value, "Unit": unit}


def put(site_up, api_up, latency_ms=None):
    """4 custom metrics only (each costs money): Up per check, latency of the slower call."""
    all_up = min(site_up, api_up)
    data = [metric("Up", "site", site_up, "Count"), metric("Up", "api", api_up, "Count"),
            metric("Up", "all", all_up, "Count")]
    if latency_ms is not None:
        data.append(metric("LatencyMs", "all", latency_ms, "Milliseconds"))
    cloudwatch.put_metric_data(Namespace=NAMESPACE, MetricData=data)
    return all_up


def handler(event, context):
    now = datetime.datetime.now(DHAKA)
    if now.strftime("%H:%M") > SERVICE_END:
        print(f"{now:%H:%M} Dhaka is after {SERVICE_END}: planned stop, nothing checked")
        return {"skipped": True}

    state, ip = find_server()
    if state != "running" or not ip:
        print(f"DOWN: server {INSTANCE_NAME} state={state} ip={ip}")
        put(0, 0)
        return {"up": 0, "state": state}

    # The page must load (2xx/3xx). The API must answer without a server error (< 500):
    # 401/404 would still prove that nginx, the ingress and the service are alive.
    site_up, site_ms, site_detail = check(f"http://{ip}/", ok_below=400)
    api_up, api_ms, api_detail = check(f"http://{ip}{API_PATH}", ok_below=500)
    all_up = put(site_up, api_up, max(site_ms, api_ms))

    print(f"{'UP' if all_up else 'DOWN'}: ip={ip} site={site_detail} {site_ms:.0f} ms, "
          f"api={api_detail} {api_ms:.0f} ms")
    return {"up": all_up, "site": site_detail, "api": api_detail}
