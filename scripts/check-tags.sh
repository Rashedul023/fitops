#!/usr/bin/env bash
# Lists every resource tagged Owner=trainee-30251 and shows which of the 5 required tags is missing,
# and whether the Name follows trainee-30251-fitops-<type>-<role>[-<nn>] (#660653).
# Run from the repo root in Git Bash:  export AWS_PROFILE=fitops;  bash scripts/check-tags.sh
set -euo pipefail
REGION=ap-south-1
OUT=fitops-tags.json                      # relative path: works for Git Bash AND Windows Python
PY=$(command -v python3 || command -v python || command -v py) || { echo "Python not found"; exit 1; }

aws resourcegroupstaggingapi get-resources --region "$REGION" \
  --tag-filters Key=Owner,Values=trainee-30251 --output json > "$OUT"

"$PY" - "$OUT" <<'PY'
import json, re, sys
need = ["Name", "Owner", "Project", "Environment", "CostCenter"]
rx = re.compile(r"^trainee-30251-fitops-[a-z0-9]+(-[a-z0-9]+)*$")
rows = json.load(open(sys.argv[1]))["ResourceTagMappingList"]
bad = 0
print(f"{'RESOURCE':55} {'NAME':45} RESULT")
for r in sorted(rows, key=lambda r: r["ResourceARN"]):
    t = {x["Key"]: x["Value"] for x in r["Tags"]}
    miss = [k for k in need if k not in t]
    name = t.get("Name", "-")
    ok_name = bool(rx.match(name))
    res = "OK" if not miss and ok_name else ("MISSING " + ",".join(miss) if miss else "") + ("" if ok_name else " BAD-NAME")
    bad += res != "OK"
    arn = r["ResourceARN"].split(":", 5)[-1][-55:]
    print(f"{arn:55} {name[:45]:45} {res.strip()}")
print(f"\n{len(rows)} resources, {bad} with problems")
PY
rm -f "$OUT"
