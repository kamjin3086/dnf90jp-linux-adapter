#!/usr/bin/env bash
set -u
R=~/Downloads/90jp-dnf/.proton-probe/g2
NC=$R/pfx/drive_c/dnf/数据库/state/launcher/native-control.json
source $R/env.sh
export WINEDEBUG=-all
rm -f /tmp/g0ctrl.log
cd "$R/pfx/drive_c/dnf/启动器"
nohup timeout 180 wine64 arad-control.exe -native=false > /tmp/g0ctrl.log 2>&1 &
for i in $(seq 1 30); do EP=$(grep -oE "https://127.0.0.1:[0-9]+" /tmp/g0ctrl.log|head -1); [ -n "${EP:-}" ] && break; sleep 1; done
echo "ENDPOINT=$EP"
T=$(python3 ~/Downloads/90jp-dnf/tools/wine_dpapi_decrypt.py "$NC" 2>/dev/null | python3 -c "import json,sys;print(json.load(sys.stdin)['launcher'])")
echo "TOK=$T"
# keepalive loop
( while true; do curl -sk -m 3 -X POST "$EP/api/v1/ui/presence" -H "Authorization: Bearer $T" >/dev/null 2>&1; sleep 8; done ) & KA=$!
sleep 1
echo "--- no-token session:"; curl -sk -m 4 "$EP/api/v1/session" | head -c 200; echo
echo "--- bearer session (full):"; curl -sk -m 4 "$EP/api/v1/session" -H "Authorization: Bearer $T" > /tmp/sess.json; python3 -m json.tool /tmp/sess.json 2>/dev/null | head -40
echo "--- PUT client-directory:"; curl -sk -m 5 -X PUT "$EP/api/v1/client-directory" -H "Authorization: Bearer $T" -H "Content-Type: application/json" -d '{"path":"C:\\dnf\\client"}' | head -c 200; echo
echo "--- POST actions/start-server:"; curl -sk -m 10 -X POST "$EP/api/v1/actions/start-server" -H "Authorization: Bearer $T" | head -c 300; echo
sleep 3
echo "--- session again:"; curl -sk -m 4 "$EP/api/v1/session" -H "Authorization: Bearer $T" | python3 -c "import json,sys;d=json.load(sys.stdin);print(json.dumps(d.get('state',d),ensure_ascii=False)[:400])"
kill $KA 2>/dev/null
tail -4 /tmp/g0ctrl.log
