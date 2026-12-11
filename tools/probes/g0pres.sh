#!/usr/bin/env bash
set -u
R=~/Downloads/90jp-dnf/.proton-probe/g2
NC=$R/pfx/drive_c/dnf/数据库/state/launcher/native-control.json
source $R/env.sh
export WINEDEBUG=-all
rm -f /tmp/g0ctrl.log
cd "$R/pfx/drive_c/dnf/启动器"
nohup timeout 150 wine64 arad-control.exe -native=false > /tmp/g0ctrl.log 2>&1 &
for i in $(seq 1 30); do EP=$(grep -oE "https://127.0.0.1:[0-9]+" /tmp/g0ctrl.log|head -1); [ -n "${EP:-}" ] && break; sleep 1; done
TOK=$(python3 ~/Downloads/90jp-dnf/tools/wine_dpapi_decrypt.py "$NC" 2>/dev/null | python3 -c "import json,sys;print(json.load(sys.stdin)['launcher'])")
A=(-H "Authorization: Bearer $TOK" -H "X-ARAD-Desktop-Role: launcher")
CPID=$(pgrep -f "[a]rad-control.exe" | tail -1)
for body in '{}' '{"hwnd":0}' '{"pid":'$CPID'}' '{"window":1}' '{"attached":true}' '{"role":"launcher"}' '{"state":"attached"}'; do
  code=$(curl -sk -m 4 -X POST "$EP/api/v1/ui/presence" "${A[@]}" -H "Content-Type: application/json" -d "$body" -o /tmp/p.out -w "%{http_code}")
  echo "[$code] body=$body -> $(head -c 110 /tmp/p.out)"
done
echo "--- GET presence:"
curl -sk -m 4 "$EP/api/v1/ui/presence" "${A[@]}" -o /tmp/p.out -w "[%{http_code}]\n"; head -c 150 /tmp/p.out; echo
tail -2 /tmp/g0ctrl.log
