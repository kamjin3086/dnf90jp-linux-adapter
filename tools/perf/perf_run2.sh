#!/bin/bash
# perf_run2.sh <tag> [dropcache] — 全自动冷/热启动测量
TAG=$1; DROPC=$2
P=/home/kamjin/Downloads/90jp-dnf/.proton-probe/perf
L=$P/logs; mkdir -p $L/bin
printf '#!/bin/sh\necho "$1" >> %s/url_%s\necho "$@" >> %s/url_%s.raw\n' "$L" "$TAG" > $L/bin/xdg-open; chmod +x $L/bin/xdg-open
export WINEPREFIX=$P/pfx WINEDEBUG=-all DISPLAY=:97 WINEDLLOVERRIDES=mscoree,mshtml= PATH=$L/bin:$PATH
WEBDIR=$P/pfx/drive_c/webver/AradServer/启动器/web
DB=$P/pfx/drive_c/webver/AradServer/数据库
CACHE=$DB/state/launcher/cache
CLI=$P/pfx/drive_c/users/alt/Desktop/Games/dnf-90jp/DNF_JP_90_Full
GLOG=$CLI/aradLog/game.log
TL=$L/timeline_$TAG.txt; rm -f "$TL" $L/url_$TAG
ts(){ echo "$1 $(date +%s.%N | awk '{printf "%.3f",$1/1e9}')" >> "$TL"; }
now(){ date +%s.%N; }
log(){ echo "[$TAG] $*"; }
# 全停 + 可选冷缓存
pkill -x arad-game.exe 2>/dev/null; pkill -f "[A]RADServer.exe" 2>/dev/null; sleep 3
python3 -c "import sqlite3,sys;c=sqlite3.connect(sys.argv[1]);c.execute('PRAGMA wal_checkpoint(TRUNCATE)');c.close()" "$DB/arad.sqlite3" 2>/dev/null
sync; [ "$DROPC" = dropcache ] && { echo 3 | sudo -n tee /proc/sys/vm/drop_caches >/dev/null && log "cache-dropped"; }
ls -luR "$CACHE" > "$L/cache_before_$TAG.txt" 2>/dev/null
find "$CACHE" -type f 2>/dev/null | wc -l > "$L/cache_count_before_$TAG.txt"
ts t0_launch
cd "$WEBDIR" || exit 9
setsid nohup wine64 ARADServer.exe > "$L/console_$TAG.log" 2>&1 < /dev/null &
for i in $(seq 1 200); do sleep 0.5; [ -s "$L/url_$TAG" ] && break; done
URL=$(tail -1 "$L/url_$TAG"); B=${URL%%#*}; TOK=${URL##*#}
ts t1_server_ready; log "URL=$URL"
H=(-H "X-ARAD-Session: $TOK" -H "Origin: $B" -H "Referer: $B/" -H "Content-Type: application/json")
T0=$(now)
curl -s -m30 "${H[@]}" -X POST "$B/api/v1/actions/start-server" > "$L/startserver_$TAG.json"
# 采样器全程
( END=$(( $(date +%s) + 480 )); while [ $(date +%s) -lt $END ]; do ps -eo pid,rss,pcpu,args --sort=-rss | grep -aiE "arad-game|game_server|login_server" | grep -av grep | sed "s|^|$(date +%s.%N) |"; sleep 0.5; done > "$L/sampler_$TAG.csv" 2>/dev/null ) & SMP=$!
for i in $(seq 1 400); do sleep 2; n=$(ss -ltn | grep -cE ':(7001|10010) '); [ "$n" -ge 2 ] && break; done
ts t4_services_listening; log "services: $(( $(now) - T0 ))s after start-server"
for i in $(seq 1 120); do sleep 1; pgrep -x arad-game.exe >/dev/null && break; done
ts t5_client_proc
ps -eo args | grep -ao -- "-pvf-startup-mod-key[= ][^ ]*" | sort -u > "$L/pvfkey_$TAG.txt"
LAST=0; STABLE=0
for i in $(seq 1 140); do sleep 5; C=$(grep -ac CHECKPOINT "$GLOG" 2>/dev/null); C=${C:-0}
  [ "$C" -gt 0 ] && [ "$C" = "$LAST" ] && STABLE=$((STABLE+1)) || STABLE=0; LAST=$C
  [ $STABLE -ge 4 ] && break; done
ts t6_game_settled
sleep 3; ps -eo args | grep -ao -- "-pvf-startup-mod-key[= ][^ ]*" | sort -u >> "$L/pvfkey_$TAG.txt"; sort -u "$L/pvfkey_$TAG.txt" -o "$L/pvfkey_$TAG.txt"
kill $SMP 2>/dev/null
grep -a "\[startup\]\[CHECKPOINT\]" "$GLOG" > "$L/checkpoints_$TAG.log" 2>/dev/null
ls -luR "$CACHE" > "$L/cache_after_$TAG.txt" 2>&1
find "$CACHE" -type f 2>/dev/null | wc -l > "$L/cache_count_after_$TAG.txt"
DISPLAY=:97 xwininfo -root -tree 2>/dev/null | grep -aE '0x[0-9a-f]+ .*": \(' | head -6 > "$L/windows_$TAG.txt"
ts t9_end
awk -v f="$L/checkpoints_$TAG.log" 'BEGIN{m=0} {if (match($0,/elapsed_ms=[0-9]+/)) {e=substr($0,RSTART+11,RLENGTH-11)+0; if(e>m)m=e}} END{printf "[%s] client internal startup = %d ms\n", "TAG", m}'
log "done $(now)"
