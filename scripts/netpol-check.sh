#!/usr/bin/env bash
# Shows that the network policies work (#660692, DR-33): tries connections from inside the running
# pods and compares each result with what should happen. Read-only: it only opens a TCP connection.
#   bash scripts/netpol-check.sh fitops-dev        (DEV VM)
#   bash netpol-check.sh fitops-prod               (PROD shell, after copying the file there)
# Exit code 0 when every result is as expected.
set -uo pipefail
NS=${1:-fitops-prod}
ok=0; bad=0

# TCP connect from a Python pod (member-, membership-, notification-service): prints open / blocked
py_tcp() {  # deploy host port
  kubectl -n "$NS" exec "deploy/$1" -- python -c "
import socket, sys
try:
    socket.create_connection(('$2', $3), 3).close(); print('open')
except Exception:
    print('blocked'); sys.exit(1)" 2>/dev/null | grep -q open
}
# TCP connect from class-service (Node.js)
node_tcp() {  # host port
  kubectl -n "$NS" exec deploy/class-service -- node -e "
const s = require('net').connect($2, '$1');
s.on('connect', () => { console.log('open'); process.exit(0); });
s.on('error', () => process.exit(1));
setTimeout(() => process.exit(1), 3000);" 2>/dev/null | grep -q open
}
# HTTP from the frontend (nginx image has busybox wget)
fe_http() {  # url
  kubectl -n "$NS" exec deploy/frontend -- wget -q -T 3 -O /dev/null "$1" 2>/dev/null
}

check() {  # expected(ALLOW|BLOCK) description command...
  local want=$1 desc=$2; shift 2
  if "$@"; then got=ALLOW; else got=BLOCK; fi
  if [ "$got" = "$want" ]; then res=ok; ok=$((ok + 1)); else res="UNEXPECTED"; bad=$((bad + 1)); fi
  printf '%-6s %-58s expected %-5s %s\n' "$got" "$desc" "$want" "$res"
}

echo "$(date '+%F %T') network policy check in namespace $NS"
echo "--- paths the app needs"
check ALLOW "frontend -> member-service:8001 (/healthz)"        fe_http http://member-service:8001/healthz
check ALLOW "frontend -> class-service:8003 (/healthz)"         fe_http http://class-service:8003/healthz
check ALLOW "member-service -> postgres:5432"                   py_tcp member-service postgres 5432
check ALLOW "membership-service -> redis:6379"                  py_tcp membership-service redis 6379
check ALLOW "notification-service -> redis:6379"                py_tcp notification-service redis 6379
check ALLOW "class-service -> membership-service:8002"          node_tcp membership-service 8002
echo "--- paths nobody needs"
check BLOCK "notification-service -> postgres:5432"             py_tcp notification-service postgres 5432
check BLOCK "member-service -> redis:6379"                      py_tcp member-service redis 6379
check BLOCK "member-service -> membership-service:8002"         py_tcp member-service membership-service 8002
check BLOCK "membership-service -> member-service:8001"         py_tcp membership-service member-service 8001
check BLOCK "class-service -> member-service:8001"               node_tcp member-service 8001
check BLOCK "member-service -> instance metadata 169.254.169.254:80" py_tcp member-service 169.254.169.254 80
check BLOCK "member-service -> internet 1.1.1.1:443"            py_tcp member-service 1.1.1.1 443
check BLOCK "class-service -> internet 1.1.1.1:443"             node_tcp 1.1.1.1 443
echo "$(date '+%F %T') expected results: $ok, unexpected: $bad"
[ "$bad" -eq 0 ]
