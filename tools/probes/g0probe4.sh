#!/usr/bin/env bash
set -u
R=~/Downloads/90jp-dnf/.proton-probe/g2
NC=$R/pfx/drive_c/dnf/数据库/state/launcher/native-control.json
source $R/env.sh
export WINEDEBUG=-all
rm -f /tmp/g0ctrl.log
cd "$R/pfx/drive_c/dnf/启动器"
nohup timeout 200 wine64 arad-control.exe -native=false > /tmp/g0ctrl.log 2>&1 &
for i in $(seq 1 30); do EP=$(grep -oE "https://127.0.0.1:[0-9]+" /tmp/g0ctrl.log|head -1); [ -n "${EP:-}" ] && break; sleep 1; done
echo "ENDPOINT=$EP"
T=$(python3 ~/Downloads/90jp-dnf/tools/wine_dpapi_decrypt.py "$NC" 2>/dev/null | python3 -c "import json,sys;print(json.load(sys.stdin)['launcher'])")
rm -f /tmp/cj.txt
echo "=== 1) POST presence (X-ARAD-Desktop-Token + Role), full resp:"
curl -sk -m 5 -c /tmp/cj.txt -D - -X POST "$EP/api/v1/ui/presence" -H "X-ARAD-Desktop-Token: $T" -H "X-ARAD-Desktop-Role: launcher" | head -15
echo "=== 2) GET session WITH cookiejar + bearer:"
curl -sk -m 5 -b /tmp/cj.txt -c /tmp/cj.txt "$EP/api/v1/session" -H "Authorization: Bearer $T" -H "X-ARAD-Desktop-Role: launcher" -o /tmp/s.out -w "code=%{http_code}\n"; head -c 150 /tmp/s.out; echo
echo "=== 3) GET session X-ARAD-Desktop-Token:"
curl -sk -m 5 "$EP/api/v1/session" -H "X-ARAD-Desktop-Token: $T" -H "X-ARAD-Desktop-Role: launcher" -o /tmp/s.out -w "code=%{http_code}\n"; head -c 150 /tmp/s.out; echo
echo "=== 4) GET health plain:"
curl -sk -m 5 "$EP/api/v1/health" -o /tmp/h.out -w "code=%{http_code}\n"; head -c 150 /tmp/h.out; echo
echo "=== 5) POST session (handshake?):"
curl -sk -m 5 -X POST "$EP/api/v1/session" -H "Authorization: Bearer $T" -o /tmp/s.out -w "code=%{http_code}\n"; head -c 200 /tmp/s.out; echo
echo "=== 6) GET events stream (SSE?):"
curl -sk -m 4 "$EP/api/v1/events?after=0" -H "Authorization: Bearer $T" -o /tmp/e.out -w "code=%{http_code}\n"; head -c 200 /tmp/e.out; echo
echo "=== 7) GET session again (after elapsed):"
sleep 20
curl -sk -m 5 "$EP/api/v1/session" -H "Authorization: Bearer $T" -H "X-ARAD-Desktop-Role: launcher" -o /tmp/s.out -w "code=%{http_code}\n"; head -c 150 /tmp/s.out; echo
tail -3 /tmp/g0ctrl.log
