#!/usr/bin/env bash
# tests/dnf-start-vibration.sh —— deck/dnf-start.sh 震动守护进程自动启停测试
#
# 原则：
#   · source deck/dnf-start.sh 后直接调用生产函数（vibration_start/vibration_stop/cleanup/main），
#     不复制被测代码；daemon.py 用 $TMP/repo/vibration/daemon.py 桩（写 marker 到 --log-file 后 sleep）。
#   · 全程离线：不启动容器/游戏/Steam；main() 集成用桩替换外部依赖。
#   · 断言：pidfile 生命周期、进程存活、日志、清理与幂等。
#
# 运行：bash tests/dnf-start-vibration.sh   （全过 exit 0，否则 exit 1）
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
TMP=$(mktemp -d "${TMPDIR:-/tmp}/dnf-vibration-test.XXXXXX")
mkdir -p "$TMP/repo/vibration"
cat >"$TMP/repo/vibration/daemon.py" <<'PY'
import os, signal, sys, time
log = sys.argv[sys.argv.index("--log-file")+1] if "--log-file" in sys.argv else "/dev/null"
def append(line):
    with open(log, "a", encoding="utf-8") as f:
        f.write(line + "\n")
def on_term(signum, frame):
    # 模拟真实 daemon 的优雅收尾（停马达 + 关 fd 需要一点时间）：
    # 若被 SIGKILL 直接打死，marker 会缺失——测试凭此区分 SIGTERM 与 SIGKILL
    time.sleep(0.2)
    append("stub-daemon-graceful-stop pid=%d" % os.getpid())
    sys.exit(0)
signal.signal(signal.SIGTERM, on_term)
append("stub-daemon-started pid=%d args=%s" % (os.getpid(), " ".join(sys.argv[1:])))
time.sleep(30)
PY

export DNF_START_LOG="$TMP/dnf-start.log"
export LOG="$TMP/dnf-start.log"
export VIB_PIDFILE="$TMP/vib.pid"
export VIB_LOG="$TMP/vib.log"

fail(){ echo "FAIL: $*" >&2; exit 1; }
pass(){ echo "PASS: $*"; }

# 兜底：测试中途失败也杀掉桩 daemon（只读纯数字 pidfile，不误杀）
kill_leftover(){
    local p
    [ -f "$VIB_PIDFILE" ] || return 0
    p=$(cat "$VIB_PIDFILE" 2>/dev/null)
    case "$p" in ''|*[!0-9]*) ;; *) kill "$p" 2>/dev/null || true ;; esac
}
trap 'kill_leftover; rm -rf "$TMP"' EXIT

# shellcheck disable=SC1091
source "$ROOT/deck/dnf-start.sh"
REPO="$TMP/repo"

# 最多等 2 秒让 pid 结束（含回收僵尸进程）；rc0=已死
wait_dead(){
    local p=$1 i=0 st
    while [ "$i" -lt 20 ]; do
        if ! kill -0 "$p" 2>/dev/null; then wait "$p" 2>/dev/null || true; return 0; fi
        st=$(ps -o stat= -p "$p" 2>/dev/null | tr -d ' ')
        case "$st" in Z*) wait "$p" 2>/dev/null || true; return 0 ;; esac
        sleep 0.1; i=$((i+1))
    done
    return 1
}

# 等桩 daemon 把 marker 写进 $VIB_LOG（最多 3 秒）
wait_stub_log(){
    local i=0
    while [ "$i" -lt 30 ]; do
        grep -q "stub-daemon-started" "$VIB_LOG" 2>/dev/null && return 0
        sleep 0.1; i=$((i+1))
    done
    return 1
}

# ---- 1. DNF_VIBRATION=0 跳过且记日志 ----
DNF_VIBRATION=0 vibration_start || fail "disabled vibration_start returned nonzero"
[ -f "$VIB_PIDFILE" ] && fail "disabled should not create pidfile"
grep -qF "DNF_VIBRATION=0" "$DNF_START_LOG" || fail "disabled should log DNF_VIBRATION=0"
pass "DNF_VIBRATION=0 skips daemon and logs"

# ---- 2. 缺 daemon 脚本时跳过且记日志 ----
mv "$TMP/repo/vibration/daemon.py" "$TMP/daemon.py.bak"
: >"$DNF_START_LOG"
DNF_VIBRATION=1 vibration_start || fail "missing daemon vibration_start returned nonzero"
[ -f "$VIB_PIDFILE" ] && fail "missing daemon should not create pidfile"
grep -qF "振动守护进程脚本不存在" "$DNF_START_LOG" || fail "missing daemon should log skip"
mv "$TMP/daemon.py.bak" "$TMP/repo/vibration/daemon.py"
pass "missing daemon script skips cleanly and logs"

# ---- 3. 正常启动 ----
: >"$DNF_START_LOG"
: >"$VIB_LOG"
vibration_start || fail "vibration_start returned nonzero"
[ -f "$VIB_PIDFILE" ] || fail "pidfile missing"
pid1=$(cat "$VIB_PIDFILE")
case "$pid1" in ''|*[!0-9]*) fail "pidfile not pure numeric: $pid1" ;; esac
kill -0 "$pid1" 2>/dev/null || fail "daemon not alive"
wait_stub_log || fail "daemon log missing stub-daemon-started"
grep -qF -- "--log-file $VIB_LOG" "$VIB_LOG" || fail "daemon not passed --log-file $VIB_LOG"
grep -qF "振动守护进程已启动 pid=$pid1" "$DNF_START_LOG" || fail "start log missing pid=$pid1"
pass "vibration_start launches daemon"

# ---- 4. 重复启动：替换旧实例 ----
vibration_start || fail "second vibration_start returned nonzero"
pid2=$(cat "$VIB_PIDFILE")
[ "$pid2" != "$pid1" ] || fail "second start should replace old daemon"
wait_dead "$pid1" || fail "old daemon still alive"
kill -0 "$pid2" 2>/dev/null || fail "new daemon not alive"
pass "vibration_start is idempotent/replaces old daemon"

# ---- 5. 停止：杀进程、删 pidfile、幂等 ----
: >"$DNF_START_LOG"
vibration_stop || fail "vibration_stop returned nonzero"
[ ! -f "$VIB_PIDFILE" ] || fail "pidfile not removed"
wait_dead "$pid2" || fail "daemon still alive after stop"
grep -qF "振动守护进程已停止 pid=$pid2" "$DNF_START_LOG" || fail "stop log missing pid=$pid2"
vibration_stop || fail "second vibration_stop returned nonzero"
[ ! -f "$VIB_PIDFILE" ] || fail "pidfile appeared after second stop"
pass "vibration_stop stops daemon, cleans pidfile, is idempotent"

# ---- 6. 异常 pidfile：空 / 非纯数字 / 0 都安全且不误杀 ----
: >"$VIB_PIDFILE"
vibration_stop || fail "empty pidfile should be safe"
[ ! -f "$VIB_PIDFILE" ] || fail "empty pidfile not removed"

printf '%sabc\n' "$$" >"$VIB_PIDFILE"
vibration_stop || fail "non-numeric pidfile should be safe"
[ ! -f "$VIB_PIDFILE" ] || fail "non-numeric pidfile not removed"

if command -v setsid >/dev/null 2>&1; then
    # 在独立会话里试 pid 0：即使实现有误（kill 0 会打中整组）也不会伤到本测试；
    # -w 让 setsid 等到子进程结束，避免 fork 后异步返回造成竞态
    setsid -w bash -c 'set -u; source "'"$ROOT"'/deck/dnf-start.sh"; printf "0\n" >"$VIB_PIDFILE"; vibration_stop' \
        >/dev/null 2>&1 || fail "pid 0 pidfile should be safe"
    [ ! -f "$VIB_PIDFILE" ] || fail "pid 0 pidfile not removed"
fi
pass "abnormal pidfiles are ignored safely"

# ---- 6b. PID 复用保护：pidfile 指向无关进程时不 kill，只清 pidfile ----
sleep 30 &
other_pid=$!
printf '%s\n' "$other_pid" >"$VIB_PIDFILE"
: >"$DNF_START_LOG"
vibration_stop || fail "reused pid vibration_stop returned nonzero"
kill -0 "$other_pid" 2>/dev/null || fail "reused pid: unrelated process was killed"
[ ! -f "$VIB_PIDFILE" ] || fail "reused pid: pidfile not removed"
grep -qF "PID 已被其它进程复用" "$DNF_START_LOG" || fail "reused pid: warning missing"
kill "$other_pid" 2>/dev/null || true
wait "$other_pid" 2>/dev/null || true
pass "vibration_stop refuses to kill unrelated reused PID"

# ---- 7. cleanup() 调用 vibration_stop（非本实例容器也停 daemon）----
vibration_start || fail "vibration_start before cleanup test failed"
pid3=$(cat "$VIB_PIDFILE")
( CLEANED=0; FORCE_STOP=0; OUR_CID=""; cleanup ) || fail "cleanup returned nonzero"
[ ! -f "$VIB_PIDFILE" ] || fail "cleanup did not stop vibration daemon (pidfile remains)"
wait_dead "$pid3" || fail "cleanup left vibration daemon alive"
pass "cleanup calls vibration_stop"

# ---- 8. main() 集成：start_aradserver 成功后启动、失败不启动 ----
if [ -e /tmp/dnf-start.pid ]; then
    echo "SKIP: /tmp/dnf-start.pid 已存在（可能有真实 dnf-start 实例），跳过 main() 集成测试"
else
    rm -f "$VIB_PIDFILE"
    : >"$VIB_LOG"
    : >"$DNF_START_LOG"
    # shellcheck disable=SC2034
    ( MODE=web
      DNF_KEEP_SERVER=0
      start_aradserver(){ return 0; }
      make_xdg_shim(){ :; }
      sync_xauth(){ :; }
      env_dump(){ :; }
      open_web(){ :; }
      wait_window(){ return 0; }
      client_window(){ :; }
      client_proc(){ :; }
      state_line(){ echo stub; }
      touch_active(){ :; }
      sleep(){ :; }
      main ) >/dev/null 2>&1
    rm -f /tmp/dnf-start.pid
    [ -f "$VIB_PIDFILE" ] || fail "main did not call vibration_start after start_aradserver"
    pid4=$(cat "$VIB_PIDFILE")
    kill -0 "$pid4" 2>/dev/null || fail "main-started daemon not alive"
    wait_stub_log || fail "main-started daemon log missing"
    grep -qF "振动守护进程已启动 pid=$pid4" "$DNF_START_LOG" || fail "main start log missing"
    pass "main calls vibration_start after start_aradserver succeeds"

    # start_aradserver 失败：不启动 daemon，且 cleanup 收尾、exit 1
    vibration_stop || fail "stop after main test failed"
    : >"$DNF_START_LOG"
    ( MODE=web
      DNF_KEEP_SERVER=0
      start_aradserver(){ return 1; }
      make_xdg_shim(){ :; }
      sync_xauth(){ :; }
      env_dump(){ :; }
      open_web(){ :; }
      wait_window(){ return 0; }
      client_window(){ :; }
      client_proc(){ :; }
      state_line(){ echo stub; }
      touch_active(){ :; }
      sleep(){ :; }
      main ) >/dev/null 2>&1
    rc=$?
    rm -f /tmp/dnf-start.pid
    [ "$rc" = "1" ] || fail "start_aradserver failure should exit 1, got rc=$rc"
    [ -f "$VIB_PIDFILE" ] && fail "failed start_aradserver must not start vibration daemon"
    pass "start_aradserver failure exits 1 without starting daemon"

    # ---- 8b. 单实例守卫生效时不得触发 EXIT trap 杀掉运行中的 daemon（I1 回归）----
    rm -f "$VIB_PIDFILE"
    : >"$VIB_LOG"
    : >"$DNF_START_LOG"
    vibration_start || fail "existing-instance setup: vibration_start failed"
    daemon_pid=$(cat "$VIB_PIDFILE")
    kill -0 "$daemon_pid" 2>/dev/null || fail "existing-instance setup: daemon not alive"
    sleep 30 &
    fake_pid=$!
    printf '%s\n' "$fake_pid" >/tmp/dnf-start.pid
    rc=0
    (
        trap cleanup EXIT INT TERM
        MODE=web
        DNF_KEEP_SERVER=0
        start_aradserver(){ return 1; }
        make_xdg_shim(){ :; }
        sync_xauth(){ :; }
        env_dump(){ :; }
        open_web(){ :; }
        wait_window(){ return 0; }
        client_window(){ :; }
        client_proc(){ :; }
        state_line(){ echo stub; }
        touch_active(){ :; }
        sleep(){ :; }
        main
    ) >"$TMP/dup.out" 2>&1 || rc=$?
    kill "$fake_pid" 2>/dev/null || true
    wait "$fake_pid" 2>/dev/null || true
    [ "$rc" = "0" ] || fail "existing-instance guard should exit 0, got rc=$rc"
    grep -qF "已有实例在运行" "$TMP/dup.out" || fail "existing-instance guard message missing"
    [ -f "$VIB_PIDFILE" ] || fail "existing-instance guard removed daemon pidfile"
    [ "$(cat "$VIB_PIDFILE")" = "$daemon_pid" ] || fail "existing-instance guard changed daemon pidfile"
    kill -0 "$daemon_pid" 2>/dev/null || fail "existing-instance guard killed running daemon"
    [ "$(cat /tmp/dnf-start.pid)" = "$fake_pid" ] || fail "existing-instance guard should leave running instance pidfile intact"
    rm -f /tmp/dnf-start.pid
    vibration_stop || fail "existing-instance cleanup stop failed"
    wait_dead "$daemon_pid" || fail "existing-instance cleanup left daemon alive"
    pass "existing-instance guard exits 0 without stopping running daemon"
fi

# ---- 9. 非子进程停止：必须给 daemon SIGTERM 优雅收尾的机会，不能直接 SIGKILL ----
# 场景：另开一个进程（独立 --stop / 另一实例）调 vibration_stop，daemon 不是调用者的子进程。
: >"$VIB_LOG"
: >"$DNF_START_LOG"
rm -f "$VIB_PIDFILE"
# 用一次性的 bash -c 启动后立刻退出，让桩 daemon 被 init 接管（不是测试 shell 的子进程）
bash -c 'nohup python3 "$1" --log-file "$2" >/dev/null 2>&1 & printf "%s\n" "$!" >"$3"' _ \
    "$TMP/repo/vibration/daemon.py" "$VIB_LOG" "$VIB_PIDFILE"
[ -f "$VIB_PIDFILE" ] || fail "non-child setup: pidfile missing"
pid5=$(cat "$VIB_PIDFILE")
wait_stub_log || fail "non-child setup: daemon did not start"
kill -0 "$pid5" 2>/dev/null || fail "non-child setup: daemon not alive"
if [ "$(ps -o ppid= -p "$pid5" 2>/dev/null | tr -d ' ')" = "$$" ]; then
    fail "non-child setup: daemon is still a child of the test shell"
fi
vibration_stop || fail "non-child vibration_stop returned nonzero"
[ ! -f "$VIB_PIDFILE" ] || fail "non-child: pidfile not removed"
wait_dead "$pid5" || fail "non-child: daemon still alive after stop"
grep -qF "stub-daemon-graceful-stop pid=$pid5" "$VIB_LOG" \
    || fail "non-child daemon did not get graceful SIGTERM stop (was killed too early)"
pass "non-child vibration_stop delivers SIGTERM and daemon exits gracefully"

echo "ALL PASS"
