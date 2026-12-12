#!/usr/bin/env bash
# G0: probe desktopauth header matrix against live control endpoint
set -u
R=~/Downloads/90jp-dnf/.proton-probe/g2
NC=$R/pfx/drive_c/dnf/数据库/state/launcher/native-control.json
source $R/env.sh
export WINEDEBUG=-all
rm -f /tmp/g0ctrl.log
cd "$R/pfx/drive_c/dnf/启动器"
nohup timeout 120 wine64 arad-control.exe -native=false > /tmp/g0ctrl.log 2>&1 &
# wait for READY + endpoint
for i in $(seq 1 30); do
  EP=$(grep -oE "https://127.0.0.1:[0-9]+" /tmp/g0ctrl.log | head -1)
  [ -n "${EP:-}" ] && break
  sleep 1
done
echo "ENDPOINT=$EP"
HOST=${EP#https://}
tok() { python3 -c "import json,sys;print(json.load(open(sys.argv[1]))['$1'])" "$NC" 2>/dev/null || true; }
# tokens may be inside decrypted json only via tool; run decrypter output:
DECR=$(python3 ~/Downloads/90jp-dnf/tools/wine_dpapi_decrypt.py "$NC" 2>/dev/null)
for name in control gm launcher server; do
  T=$(echo "$DECR" | python3 -c "import json,sys;print(json.load(sys.stdin)['$name'])")
  echo "== token=$name"
  # keepalive first: presence
  curl -sk -m 4 -o /dev/null -w "presence[%{http_code}] " -X POST "$EP/api/v1/ui/presence" -H "X-ARAD-Desktop-Token: $T" -H "X-ARAD-Desktop-Role: launcher"
  for h in "X-ARAD-Desktop-Token: $T" "Authorization: Bearer $T" "Cookie: arad_desktop=$T" "X-ARAD-Session: $T"; do
    for path in /api/v1/health /api/v1/session; do
      code=$(curl -sk -m 4 -o /tmp/probe.out -w "%{http_code}" "$EP$path" -H "$h" -H "X-ARAD-Desktop-Role: launcher")
      body=$(head -c 90 /tmp/probe.out | tr -d '\n')
      echo "  $path [$code] hdr[${h%%:*}] $body"
    done
  done
done
wait || true
