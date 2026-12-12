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
echo "ENDPOINT=$EP"
eval "$(python3 ~/Downloads/90jp-dnf/tools/wine_dpapi_decrypt.py "$NC" 2>/dev/null | python3 -c "import json,sys
for k,v in json.load(sys.stdin).items():
    if k!='certificate': print(f'TOK_{k}=\"{v}\"')")"
( while true; do curl -sk -m 3 -X POST "$EP/api/v1/ui/presence" >/dev/null 2>&1; sleep 8; done ) & KA=$!
sleep 1
for user in launcher control gm server desktop admin native; do
  for passv in "$TOK_launcher" "$TOK_control" "$TOK_gm" "$TOK_server"; do
    out=$(curl -sk -m 5 --digest -u "$user:$passv" "$EP/api/v1/session" -o /tmp/s.out -w "%{http_code}" 2>&1)
    body=$(head -c 60 /tmp/s.out | tr -d '\n')
    [ "$out" != "403" ] && echo "[$out] user=$user pass=${passv:0:4}… $body"
  done
done
echo "-- also 401 WWW-Authenticate check:"
curl -sk -m 5 -i "$EP/api/v1/session" 2>/dev/null | head -12
kill $KA 2>/dev/null
