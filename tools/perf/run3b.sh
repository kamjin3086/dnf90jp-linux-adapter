#!/bin/bash
L=/home/kamjin/Downloads/90jp-dnf/.proton-probe/perf/logs; P=/home/kamjin/Downloads/90jp-dnf/.proton-probe/perf
export ARAD_TAG=run3b; export WINEPREFIX=$P/pfx WINEDEBUG=-all DISPLAY=:97 PATH=$L/bin:$PATH
pkill -x arad-game.exe; pkill -x arad-login.exe; sleep 2
python3 -c "import sqlite3;c=sqlite3.connect('$P/pfx/drive_c/webver/AradServer/数据库/arad.sqlite3');c.execute('PRAGMA wal_checkpoint(TRUNCATE)')" 2>/dev/null
pkill -f "[A]RADServer.exe"; pkill -x wineserver; sleep 4
rm -f $L/url_run3b $L/r3b_track.txt
cd $P/pfx/drive_c/webver/AradServer/启动器/web || exit 9
date +%s.%N > $L/r3b_t0
setsid nohup wine64 ARADServer.exe > $L/console_run3b.log 2>&1 < /dev/null &
for i in $(seq 1 200); do sleep 0.5; [ -s $L/url_run3b ] && break; done
date +%s.%N > $L/r3b_t1
URL=$(tail -1 $L/url_run3b); B=${URL%%#*}; TOK=$(grep -oE '#.*' <<<"$URL" | tr -d '#')
for i in $(seq 1 30); do curl -s -m8 -H "X-ARAD-Session: $TOK" -H "Origin: $B" $B/web/v1/bootstrap | grep -q acknowledged && break; sleep 2; done
date +%s.%N > $L/r3b_tboot
# 重试 POST 直到被接受（返回非 service_transition）
for i in $(seq 1 20); do
  R=$(curl -s -m90 -H "X-ARAD-Session: $TOK" -H "Origin: $B" -H "Referer: $B/" -H "Content-Type: application/json" -X POST $B/api/v1/actions/start-server)
  echo "$R" | grep -q service_transition || break
  sleep 3
done
echo "${R:0:120}" > $L/r3b_start.txt
date +%s.%N > $L/r3b_tpost
for i in $(seq 1 400); do
  LP=$(curl -s -m3 -H "X-ARAD-Session: $TOK" $B/api/v1/launch-progress 2>/dev/null)
  N=$(ss -ltn | grep -cE ':(7001|10010) '); D=$(date +%s.%N)
  ST=$(grep -oE '"stage":"[a-z]*"|"failed":(true|false)|"percent":[0-9]*' <<<"$LP" | tr '\n' ' ')
  echo "$D ports=$N $ST" >> $L/r3b_track.txt
  { [ "$N" -ge 2 ] || grep -q true <<<"$ST"; } && break
  sleep 1
done
date +%s.%N > $L/r3b_tend
echo "== key"; ps -eo args | grep -ao -- "-pvf-startup-mod-key[= ][^ ]*" | head -1
grep -a CHECKPOINT $P/pfx/drive_c/users/alt/Desktop/Games/dnf-90jp/DNF_JP_90_Full/aradLog/game.log | tail -1
tail -4 $L/r3b_track.txt
