#!/usr/bin/env bash
# tests/dnf-start-fast-retry.sh —— deck/dnf-start.sh「快速重试」(DNF_FAST_START_RETRY) 离线回归测试
#
# 原则：
#   · 只测生产逻辑本身：source deck/dnf-start.sh 后直接调用 wait_server_ready，
#     不复制被测代码；curl/ss/sleep 等外部命令全部替换为桩。
#   · 全程离线：不联网、不启动容器/游戏/Steam、不真实 sleep（sleep 桩只推进虚拟时钟）。
#   · 断言：POST 次数、虚拟时钟（模拟时间）、ss/launch-progress 调用次数、返回值、日志。
#
# 运行：bash tests/dnf-start-fast-retry.sh   （全过 exit 0，否则 exit 1）
set -u

HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/.." && pwd)
SCRIPT="$REPO/deck/dnf-start.sh"

SB=$(mktemp -d "${TMPDIR:-/tmp}/dnf-fast-retry.XXXXXX")
trap 'rm -rf "$SB"' EXIT

export STUB_DIR="$SB"
export HOME="$SB/home"
mkdir -p "$SB/bin" "$SB/home"
export DNF_START_LOG="$SB/dnf-start.log"
export ARAD_WEB_LOG="$SB/arad-web.log"
export PORT=17681
export TOKEN=0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef   # 测试用假 token

FAILURES=0
RAN=0
RC=0
CUR_CASE=""

# ---------- 桩 ----------
cat >"$SB/bin/curl" <<'STUB_CURL'
#!/usr/bin/env bash
# 桩 curl：按 URL 分发预置响应；响应文件内容 = 真实 curl 的 stdout（body + 换行 + http_code）；
# 退出码取 $STUB_DIR/rc_<key>_<n>（无则 rc_<key>_default，再默认 0）——模拟 curl 非零退出仍输出有效响应
set -u
url="${!#}"
key=other
case "$url" in
    */api/v1/actions/start-server) key=start ;;
    */api/v1/launch-progress)      key=progress ;;
esac
n=0
[ -f "$STUB_DIR/count_$key" ] && n=$(cat "$STUB_DIR/count_$key")
n=$((n+1))
printf '%s\n' "$n" >"$STUB_DIR/count_$key"
printf 'curl %s %s\n' "$key" "$url" >>"$STUB_DIR/stub_calls"
resp=""
if [ -f "$STUB_DIR/resp_${key}_$n" ]; then
    resp="$STUB_DIR/resp_${key}_$n"
elif [ -f "$STUB_DIR/resp_${key}_default" ]; then
    resp="$STUB_DIR/resp_${key}_default"
fi
if [ -z "$resp" ]; then
    printf 'curl 桩缺少第 %s 次 %s 响应\n' "$n" "$key" >>"$STUB_DIR/FATAL"
    exit 99
fi
rc=0
if [ -f "$STUB_DIR/rc_${key}_$n" ]; then
    rc=$(cat "$STUB_DIR/rc_${key}_$n")
elif [ -f "$STUB_DIR/rc_${key}_default" ]; then
    rc=$(cat "$STUB_DIR/rc_${key}_default")
fi
cat "$resp"
exit "$rc"
STUB_CURL

cat >"$SB/bin/ss" <<'STUB_SS'
#!/usr/bin/env bash
# 桩 ss：按调用次序输出 $STUB_DIR/ss_out_<n>（无则退回 ss_out_default，再退回 ss_out），
# 退出码取 $STUB_DIR/ss_rc（模拟 ss 查询成功/失败）；调用计数存 $STUB_DIR/count_ss
set -u
printf 'ss %s\n' "$*" >>"$STUB_DIR/stub_calls"
n=0
[ -f "$STUB_DIR/count_ss" ] && n=$(cat "$STUB_DIR/count_ss")
n=$((n+1))
printf '%s\n' "$n" >"$STUB_DIR/count_ss"
rc=0
[ -f "$STUB_DIR/ss_rc" ] && rc=$(cat "$STUB_DIR/ss_rc")
[ "$rc" = "0" ] || exit "$rc"
if [ -f "$STUB_DIR/ss_out_$n" ]; then
    cat "$STUB_DIR/ss_out_$n"
elif [ -f "$STUB_DIR/ss_out_default" ]; then
    cat "$STUB_DIR/ss_out_default"
elif [ -f "$STUB_DIR/ss_out" ]; then
    cat "$STUB_DIR/ss_out"
fi
exit 0
STUB_SS

cat >"$SB/bin/sleep" <<'STUB_SLEEP'
#!/usr/bin/env bash
# 桩 sleep：不真实等待；记录调用并把秒数累加进虚拟时钟 $STUB_DIR/clock
set -u
printf 'sleep %s\n' "$*" >>"$STUB_DIR/stub_calls"
c=0
[ -f "$STUB_DIR/clock" ] && c=$(cat "$STUB_DIR/clock")
case "${1:-}" in
    ''|*[!0-9]*) : ;;
    *) c=$((c + $1)) ;;
esac
printf '%s\n' "$c" >"$STUB_DIR/clock"
STUB_SLEEP

# 其余外部命令一律惰性桩（防御：即使误入生产主流程也不产生真实副作用）
for s in podman zenity xdotool setsid timeout Xvfb xdg-open cp chmod mkfifo; do
    printf '#!/usr/bin/env bash\nprintf "%%s\\n" "%s" >>"$STUB_DIR/stub_calls"\nexit 0\n' "$s" >"$SB/bin/$s"
done
for s in pgrep pkill; do
    printf '#!/usr/bin/env bash\nprintf "%%s\\n" "%s" >>"$STUB_DIR/stub_calls"\nexit 1\n' "$s" >"$SB/bin/$s"
done
/usr/bin/chmod +x "$SB/bin/"*

export PATH="$SB/bin:$PATH"

# ---------- 加载生产脚本 ----------
# 预检（纯静态，绝不 source/执行生产脚本）：先确认脚本带 BASH_SOURCE source 守卫
# （仅直接执行时才跑 trap+main）、定义了被测函数、且守卫之外没有顶层 main/trap 调用；
# 任一不满足即安全退出——未受保护的脚本一旦被 source 会直接执行 main，不得运行。
if ! grep -qF 'if [ "${BASH_SOURCE[0]:-}" = "$0" ]; then' "$SCRIPT"; then
    echo "RED: $SCRIPT 缺少 BASH_SOURCE source 守卫——拒绝加载（source 未保护脚本会执行 main）"
    exit 1
fi
if ! grep -qF 'wait_server_ready(){' "$SCRIPT"; then
    echo "RED: $SCRIPT 未定义 wait_server_ready——快速重试功能尚未实现"
    exit 1
fi
if grep -qE '^(main|trap)([[:space:]]|$)' "$SCRIPT"; then
    echo "RED: $SCRIPT 存在 source 守卫之外的顶层 main/trap 调用——拒绝加载"
    exit 1
fi
source "$SCRIPT"

# ---------- 断言工具 ----------
ok(){ RAN=$((RAN+1)); printf '  ✓ %s\n' "$1"; }
bad(){ RAN=$((RAN+1)); FAILURES=$((FAILURES+1)); printf '  ✗ %s（期望「%s」，实际「%s」）\n' "$1" "$2" "$3"; }
assert_eq(){ if [ "$2" = "$3" ]; then ok "$1 = $3"; else bad "$1" "$2" "$3"; fi; }
assert_log_has(){ if grep -qF "$2" "$DNF_START_LOG"; then ok "$1"; else bad "$1" "日志应含「$2」" "缺失"; fi; }
assert_log_absent(){ if grep -qF "$2" "$DNF_START_LOG"; then bad "$1" "日志不应含「$2」" "出现"; else ok "$1"; fi; }
calls(){ grep -c "^$1" "$SB/stub_calls" 2>/dev/null || true; }
log_count(){ grep -cF "$1" "$DNF_START_LOG" 2>/dev/null || true; }

new_case(){ # $1=用例名 $2=DNF_FAST_START_RETRY（0=禁用/1=开启；unset=不设该开关，默认开）
    rm -f "$SB/count_start" "$SB/count_progress" "$SB/count_other" "$SB/count_ss" \
          "$SB/resp_start_1" "$SB/resp_start_2" "$SB/resp_start_3" "$SB/resp_start_default" \
          "$SB/resp_progress_1" "$SB/resp_progress_2" "$SB/resp_progress_default" \
          "$SB/rc_start_1" "$SB/rc_start_2" "$SB/rc_start_3" "$SB/rc_start_default" \
          "$SB/rc_progress_1" "$SB/rc_progress_2" "$SB/rc_progress_default" \
          "$SB/ss_out_1" "$SB/ss_out_2" "$SB/ss_out_default" \
          "$SB/FATAL" "$SB/stub_calls" "$SB/ss_out" "$SB/ss_rc"
    : >"$SB/stub_calls"
    : >"$DNF_START_LOG"
    printf '0\n' >"$SB/clock"
    : >"$SB/ss_out"
    printf '0\n' >"$SB/ss_rc"
    if [ "$2" = "unset" ]; then unset DNF_FAST_START_RETRY; else export DNF_FAST_START_RETRY="$2"; fi
    CUR_CASE="$1"
}

run_wait(){ # 调用被测生产函数；结果在 RC
    ( wait_server_ready )
    RC=$?
    if [ -f "$SB/FATAL" ]; then
        bad "[$CUR_CASE] 桩配置" "无 FATAL" "$(cat "$SB/FATAL")"
    fi
}

# 响应工厂（内容 = 真实 curl stdout：body + 换行 + http_code）
start_resp(){ printf '%s\n%s\n' "$2" "$3" >"$SB/resp_start_$1"; }        # $1=槽位 $2=body $3=code
progress_resp(){ printf '%s\n%s\n' "$2" "$3" >"$SB/resp_progress_$1"; }  # $1=槽位 $2=body $3=code
trans_503(){ start_resp "$1" '{"error":{"code":"service_transition","message":"正在打开 SQLite 并准备独立存档"}}' 503; }
ok_200(){ start_resp "$1" '{"ok":true}' 200; }
idle_progress(){ progress_resp "$1" '{"running":false,"done":false,"percent":10,"phase":"probe"}' 200; }

# ---------- 用例 ----------
echo "== C01 开关关闭：条件有利也不提前（保持原 12×5s 常规等待） =="
new_case c01 0
trans_503 1; ok_200 2; ok_200 default
idle_progress default
run_wait
assert_eq "[$CUR_CASE] 返回值(第2次POST 200→就绪)" 0 "$RC"
assert_eq "[$CUR_CASE] POST 次数" 2 "$(calls 'curl start ')"
assert_eq "[$CUR_CASE] 模拟时间(s)" 60 "$(cat "$SB/clock")"
assert_eq "[$CUR_CASE] sleep 次数" 12 "$(calls 'sleep ')"
assert_eq "[$CUR_CASE] ss 调用(每轮1次,原为2次)" 12 "$(calls 'ss ')"
assert_eq "[$CUR_CASE] launch-progress 调用(每轮1次)" 12 "$(calls 'curl progress ')"
assert_log_absent "[$CUR_CASE] 无快速重试日志" "快速重试"

echo "== C02 开启：符合条件只提前一次；第2轮再遇 503+service_transition 不再授予 =="
new_case c02 1
trans_503 1; trans_503 2; ok_200 3; ok_200 default
idle_progress default
run_wait
assert_eq "[$CUR_CASE] 返回值" 0 "$RC"
assert_eq "[$CUR_CASE] POST 次数" 3 "$(calls 'curl start ')"
assert_eq "[$CUR_CASE] 模拟时间(s)=10+60" 70 "$(cat "$SB/clock")"
assert_eq "[$CUR_CASE] sleep 次数=2+12" 14 "$(calls 'sleep ')"
assert_eq "[$CUR_CASE] 快速重试日志次数" 1 "$(log_count '快速重试')"
assert_log_has "[$CUR_CASE] 提前进入下一轮" "提前进入下一轮"
assert_log_absent "[$CUR_CASE] 无取消日志" "取消快速资格"

echo "== C03 开启：5s/10s 两次只读检查通过 → 提前进入第2轮 POST 并就绪 =="
new_case c03 1
trans_503 1; ok_200 2; ok_200 default
idle_progress default
run_wait
assert_eq "[$CUR_CASE] 返回值" 0 "$RC"
assert_eq "[$CUR_CASE] POST 次数" 2 "$(calls 'curl start ')"
assert_eq "[$CUR_CASE] 模拟时间(s)" 10 "$(cat "$SB/clock")"
assert_eq "[$CUR_CASE] sleep 次数" 2 "$(calls 'sleep ')"
assert_eq "[$CUR_CASE] ss 调用(复用每轮已有查询)" 2 "$(calls 'ss ')"
assert_eq "[$CUR_CASE] launch-progress 调用(复用每轮已有查询)" 2 "$(calls 'curl progress ')"
assert_log_has "[$CUR_CASE] 提前进入下一轮" "提前进入下一轮"
assert_log_absent "[$CUR_CASE] 无取消日志" "取消快速资格"

echo "== C04 开启：503 但 error.code 不是 service_transition → 不授予资格 =="
new_case c04 1
start_resp 1 '{"error":{"code":"launch_in_progress"}}' 503
ok_200 2; ok_200 default
idle_progress default
run_wait
assert_eq "[$CUR_CASE] 返回值" 0 "$RC"
assert_eq "[$CUR_CASE] POST 次数" 2 "$(calls 'curl start ')"
assert_eq "[$CUR_CASE] 模拟时间(s)" 60 "$(cat "$SB/clock")"
assert_log_absent "[$CUR_CASE] 无快速重试日志" "快速重试"

echo "== C04b 开启：error.code 近似但不精确（尾随空格）→ 不授予资格 =="
new_case c04b 1
start_resp 1 '{"error":{"code":"service_transition "}}' 503
ok_200 2; ok_200 default
idle_progress default
run_wait
assert_eq "[$CUR_CASE] 模拟时间(s)" 60 "$(cat "$SB/clock")"
assert_log_absent "[$CUR_CASE] 无快速重试日志" "快速重试"

echo "== C04c 开启：503 但 body 无 error 字段 → 不授予资格 =="
new_case c04c 1
start_resp 1 '{"message":"busy"}' 503
ok_200 2; ok_200 default
idle_progress default
run_wait
assert_eq "[$CUR_CASE] 模拟时间(s)" 60 "$(cat "$SB/clock")"
assert_log_absent "[$CUR_CASE] 无快速重试日志" "快速重试"

echo "== C05 开启：HTTP 500 即便 error.code=service_transition 也不资格（必须 503） =="
new_case c05 1
start_resp 1 '{"error":{"code":"service_transition"}}' 500
ok_200 2; ok_200 default
idle_progress default
run_wait
assert_eq "[$CUR_CASE] 返回值" 0 "$RC"
assert_eq "[$CUR_CASE] POST 次数" 2 "$(calls 'curl start ')"
assert_eq "[$CUR_CASE] 模拟时间(s)" 60 "$(cat "$SB/clock")"
assert_log_absent "[$CUR_CASE] 无快速重试日志" "快速重试"

echo "== C06 开启：POST 超时（HTTP 000）→ 不资格，常规等待 =="
new_case c06 1
printf '\n%s\n' 000 >"$SB/resp_start_1"
ok_200 2; ok_200 default
idle_progress default
run_wait
assert_eq "[$CUR_CASE] 返回值" 0 "$RC"
assert_eq "[$CUR_CASE] POST 次数" 2 "$(calls 'curl start ')"
assert_eq "[$CUR_CASE] 模拟时间(s)" 60 "$(cat "$SB/clock")"
assert_log_absent "[$CUR_CASE] 无快速重试日志" "快速重试"

echo "== C07 开启：503 但 body 不是合法 JSON → 不资格（须完整 JSON） =="
new_case c07 1
start_resp 1 '{not json' 503
ok_200 2; ok_200 default
idle_progress default
run_wait
assert_eq "[$CUR_CASE] 模拟时间(s)" 60 "$(cat "$SB/clock")"
assert_log_absent "[$CUR_CASE] 无快速重试日志" "快速重试"

echo "== C08 开启：running=true → 取消本次快速资格，常规等待 =="
new_case c08 1
trans_503 1; ok_200 2; ok_200 default
progress_resp default '{"running":true,"done":false,"percent":50}' 200
run_wait
assert_eq "[$CUR_CASE] 返回值" 0 "$RC"
assert_eq "[$CUR_CASE] POST 次数" 2 "$(calls 'curl start ')"
assert_eq "[$CUR_CASE] 模拟时间(s)" 60 "$(cat "$SB/clock")"
assert_eq "[$CUR_CASE] sleep 次数" 12 "$(calls 'sleep ')"
assert_log_has "[$CUR_CASE] 取消日志" "取消快速资格"
assert_log_absent "[$CUR_CASE] 无提前日志" "提前进入下一轮"

echo "== C09 done=true：既有就绪判据优先，5s 即就绪（开关开） =="
new_case c09 1
trans_503 1; ok_200 default
progress_resp default '{"running":true,"done":true,"percent":100}' 200
run_wait
assert_eq "[$CUR_CASE] 返回值" 0 "$RC"
assert_eq "[$CUR_CASE] POST 次数" 1 "$(calls 'curl start ')"
assert_eq "[$CUR_CASE] 模拟时间(s)" 5 "$(cat "$SB/clock")"
assert_eq "[$CUR_CASE] ss 调用" 1 "$(calls 'ss ')"
assert_eq "[$CUR_CASE] launch-progress 调用" 1 "$(calls 'curl progress ')"
assert_log_has "[$CUR_CASE] done 就绪日志" "launch-progress done=true"
assert_log_absent "[$CUR_CASE] 无快速重试日志" "快速重试"

echo "== C09b done=true：开关关同样按既有判据就绪 =="
new_case c09b 0
trans_503 1; ok_200 default
progress_resp default '{"running":true,"done":true,"percent":100}' 200
run_wait
assert_eq "[$CUR_CASE] 返回值" 0 "$RC"
assert_eq "[$CUR_CASE] POST 次数" 1 "$(calls 'curl start ')"
assert_eq "[$CUR_CASE] 模拟时间(s)" 5 "$(cat "$SB/clock")"
assert_log_has "[$CUR_CASE] done 就绪日志" "launch-progress done=true"

echo "== C10 双端口监听：既有就绪判据优先，且就绪前不再查 launch-progress（开关开） =="
new_case c10 1
trans_503 1; ok_200 default
printf 'Netid State Recv-Q Send-Q Local Address:Port Peer Address:Port\nLISTEN 0 128 127.0.0.1:7001 0.0.0.0:*\nLISTEN 0 128 127.0.0.1:10010 0.0.0.0:*\n' >"$SB/ss_out"
run_wait
assert_eq "[$CUR_CASE] 返回值" 0 "$RC"
assert_eq "[$CUR_CASE] POST 次数" 1 "$(calls 'curl start ')"
assert_eq "[$CUR_CASE] 模拟时间(s)" 5 "$(cat "$SB/clock")"
assert_eq "[$CUR_CASE] ss 调用" 1 "$(calls 'ss ')"
assert_eq "[$CUR_CASE] launch-progress 调用(端口就绪即停)" 0 "$(calls 'curl progress ')"
assert_log_has "[$CUR_CASE] 端口就绪日志" "端口 7001+10010 已就绪"
assert_log_absent "[$CUR_CASE] 无快速重试日志" "快速重试"

echo "== C10b 双端口：开关关同样按既有判据就绪 =="
new_case c10b 0
trans_503 1; ok_200 default
printf 'Netid State Recv-Q Send-Q Local Address:Port Peer Address:Port\nLISTEN 0 128 127.0.0.1:7001 0.0.0.0:*\nLISTEN 0 128 127.0.0.1:10010 0.0.0.0:*\n' >"$SB/ss_out"
run_wait
assert_eq "[$CUR_CASE] 返回值" 0 "$RC"
assert_eq "[$CUR_CASE] POST 次数" 1 "$(calls 'curl start ')"
assert_eq "[$CUR_CASE] 模拟时间(s)" 5 "$(cat "$SB/clock")"
assert_log_has "[$CUR_CASE] 端口就绪日志" "端口 7001+10010 已就绪"

echo "== C11 仅 7001 监听：任一端口出现即取消快速资格 =="
new_case c11 1
trans_503 1; ok_200 2; ok_200 default
idle_progress default
printf 'Netid State Recv-Q Send-Q Local Address:Port Peer Address:Port\nLISTEN 0 128 127.0.0.1:7001 0.0.0.0:*\n' >"$SB/ss_out"
run_wait
assert_eq "[$CUR_CASE] 返回值" 0 "$RC"
assert_eq "[$CUR_CASE] POST 次数" 2 "$(calls 'curl start ')"
assert_eq "[$CUR_CASE] 模拟时间(s)" 60 "$(cat "$SB/clock")"
assert_log_has "[$CUR_CASE] 取消日志" "取消快速资格"
assert_log_absent "[$CUR_CASE] 无提前日志" "提前进入下一轮"

echo "== C12 仅 10010 监听：任一端口出现即取消快速资格 =="
new_case c12 1
trans_503 1; ok_200 2; ok_200 default
idle_progress default
printf 'Netid State Recv-Q Send-Q Local Address:Port Peer Address:Port\nLISTEN 0 128 127.0.0.1:10010 0.0.0.0:*\n' >"$SB/ss_out"
run_wait
assert_eq "[$CUR_CASE] 返回值" 0 "$RC"
assert_eq "[$CUR_CASE] POST 次数" 2 "$(calls 'curl start ')"
assert_eq "[$CUR_CASE] 模拟时间(s)" 60 "$(cat "$SB/clock")"
assert_log_has "[$CUR_CASE] 取消日志" "取消快速资格"
assert_log_absent "[$CUR_CASE] 无提前日志" "提前进入下一轮"

echo "== C13 ss 查询失败：取消快速资格（失败不被管道掩盖），常规判据不受影响 =="
new_case c13 1
trans_503 1; ok_200 2; ok_200 default
idle_progress default
printf '1\n' >"$SB/ss_rc"
run_wait
assert_eq "[$CUR_CASE] 返回值" 0 "$RC"
assert_eq "[$CUR_CASE] POST 次数" 2 "$(calls 'curl start ')"
assert_eq "[$CUR_CASE] 模拟时间(s)" 60 "$(cat "$SB/clock")"
assert_log_has "[$CUR_CASE] 取消日志" "取消快速资格"
assert_log_absent "[$CUR_CASE] 无提前日志" "提前进入下一轮"

echo "== C14 launch-progress 空响应（HTTP 000）：取消快速资格 =="
new_case c14 1
trans_503 1; ok_200 2; ok_200 default
printf '\n%s\n' 000 >"$SB/resp_progress_default"
run_wait
assert_eq "[$CUR_CASE] 返回值" 0 "$RC"
assert_eq "[$CUR_CASE] POST 次数" 2 "$(calls 'curl start ')"
assert_eq "[$CUR_CASE] 模拟时间(s)" 60 "$(cat "$SB/clock")"
assert_log_has "[$CUR_CASE] 取消日志" "取消快速资格"
assert_log_absent "[$CUR_CASE] 无提前日志" "提前进入下一轮"

echo "== C15 launch-progress 坏 JSON：取消快速资格 =="
new_case c15 1
trans_503 1; ok_200 2; ok_200 default
progress_resp default '{broken' 200
run_wait
assert_eq "[$CUR_CASE] 返回值" 0 "$RC"
assert_eq "[$CUR_CASE] POST 次数" 2 "$(calls 'curl start ')"
assert_eq "[$CUR_CASE] 模拟时间(s)" 60 "$(cat "$SB/clock")"
assert_log_has "[$CUR_CASE] 取消日志" "取消快速资格"
assert_log_absent "[$CUR_CASE] 无提前日志" "提前进入下一轮"

echo "== C16 非布尔/缺失/非对象进度：全部取消快速资格 =="
for body in '{"running":false,"done":0}' '{"running":null,"done":false}' '{"running":"false","done":"false"}' '{}' '[]' '{"running":0,"done":0}'; do
    new_case "c16[$body]" 1
    trans_503 1; ok_200 2; ok_200 default
    progress_resp default "$body" 200
    run_wait
    assert_eq "[$CUR_CASE] 返回值" 0 "$RC"
    assert_eq "[$CUR_CASE] POST 次数" 2 "$(calls 'curl start ')"
    assert_eq "[$CUR_CASE] 模拟时间(s)" 60 "$(cat "$SB/clock")"
    assert_log_has "[$CUR_CASE] 取消日志" "取消快速资格"
    assert_log_absent "[$CUR_CASE] 无提前日志" "提前进入下一轮"
done

echo "== C17 第1次检查通过、第2次失败 → 不提前（两次均须通过） =="
new_case c17 1
trans_503 1; ok_200 2; ok_200 default
idle_progress 1
progress_resp 2 '{broken' 200
idle_progress default
run_wait
assert_eq "[$CUR_CASE] 返回值" 0 "$RC"
assert_eq "[$CUR_CASE] POST 次数" 2 "$(calls 'curl start ')"
assert_eq "[$CUR_CASE] 模拟时间(s)" 60 "$(cat "$SB/clock")"
assert_eq "[$CUR_CASE] sleep 次数" 12 "$(calls 'sleep ')"
assert_log_has "[$CUR_CASE] 取消日志" "取消快速资格"
assert_log_absent "[$CUR_CASE] 无提前日志" "提前进入下一轮"

echo "== C18 第1次检查失败 → 取消后第2次不再检查（不再提前） =="
new_case c18 1
trans_503 1; ok_200 2; ok_200 default
progress_resp 1 '{"running":true,"done":false}' 200
idle_progress 2
idle_progress default
run_wait
assert_eq "[$CUR_CASE] 返回值" 0 "$RC"
assert_eq "[$CUR_CASE] POST 次数" 2 "$(calls 'curl start ')"
assert_eq "[$CUR_CASE] 模拟时间(s)" 60 "$(cat "$SB/clock")"
assert_eq "[$CUR_CASE] 取消日志恰一次" 1 "$(log_count '取消快速资格')"
assert_log_absent "[$CUR_CASE] 无提前日志" "提前进入下一轮"

echo "== C19 首次 POST 200：立即就绪，无任何等待（开关开/关一致） =="
for sw in 1 0; do
    new_case "c19[开关=$sw]" "$sw"
    ok_200 1; ok_200 default
    idle_progress default
    run_wait
    assert_eq "[$CUR_CASE] 返回值" 0 "$RC"
    assert_eq "[$CUR_CASE] POST 次数" 1 "$(calls 'curl start ')"
    assert_eq "[$CUR_CASE] 模拟时间(s)" 0 "$(cat "$SB/clock")"
    assert_eq "[$CUR_CASE] sleep 次数" 0 "$(calls 'sleep ')"
    assert_eq "[$CUR_CASE] ss 调用" 0 "$(calls 'ss ')"
    assert_eq "[$CUR_CASE] launch-progress 调用" 0 "$(calls 'curl progress ')"
    assert_log_absent "[$CUR_CASE] 无快速重试日志" "快速重试"
done

echo "== C20 始终 503+service_transition：快速资格只用一次；重试上限仍 20；最终失败 =="
new_case c20 1
trans_503 default
idle_progress default
run_wait
assert_eq "[$CUR_CASE] 返回值(未就绪)" 1 "$RC"
assert_eq "[$CUR_CASE] POST 次数(上限不变)" 20 "$(calls 'curl start ')"
assert_eq "[$CUR_CASE] 模拟时间(s)=10+19*60" 1150 "$(cat "$SB/clock")"
assert_eq "[$CUR_CASE] sleep 次数=2+19*12" 230 "$(calls 'sleep ')"
assert_eq "[$CUR_CASE] 提前日志恰一次" 1 "$(log_count '提前进入下一轮')"
assert_log_absent "[$CUR_CASE] 无取消日志" "取消快速资格"

echo "== C21 任意本地地址绑定 7001/10010 即取消快速资格（0.0.0.0 / * / [::]；开关开/未设/关闭） =="
for sw in 1 unset 0; do
    for line in 'LISTEN 0 128 0.0.0.0:7001 0.0.0.0:*' \
                'LISTEN 0 128 *:10010 *:*' \
                'LISTEN 0 128 [::]:7001 [::]:*'; do
        new_case "c21[开关=$sw|${line}]" "$sw"
        trans_503 1; ok_200 2; ok_200 default
        idle_progress default
        printf 'Netid State Recv-Q Send-Q Local Address:Port Peer Address:Port\n%s\n' "$line" >"$SB/ss_out"
        run_wait
        assert_eq "[$CUR_CASE] 返回值" 0 "$RC"
        assert_eq "[$CUR_CASE] POST 次数" 2 "$(calls 'curl start ')"
        assert_eq "[$CUR_CASE] 模拟时间(s)" 60 "$(cat "$SB/clock")"
        if [ "$sw" != "0" ]; then
            assert_log_has "[$CUR_CASE] 取消日志" "取消快速资格"
        else
            assert_log_absent "[$CUR_CASE] 无快速重试日志" "快速重试"
        fi
        assert_log_absent "[$CUR_CASE] 无提前日志" "提前进入下一轮"
    done
done

echo "== C21b 通配双端口（0.0.0.0:7001 + [::]:10010）：常规判据不放宽到通配地址，仍取消快速资格 =="
new_case c21b 1
trans_503 1; ok_200 2; ok_200 default
idle_progress default
printf 'Netid State Recv-Q Send-Q Local Address:Port Peer Address:Port\nLISTEN 0 128 0.0.0.0:7001 0.0.0.0:*\nLISTEN 0 128 [::]:10010 [::]:*\n' >"$SB/ss_out"
run_wait
assert_eq "[$CUR_CASE] 返回值" 0 "$RC"
assert_eq "[$CUR_CASE] POST 次数" 2 "$(calls 'curl start ')"
assert_eq "[$CUR_CASE] 模拟时间(s)" 60 "$(cat "$SB/clock")"
assert_log_has "[$CUR_CASE] 取消日志" "取消快速资格"
assert_log_absent "[$CUR_CASE] 无提前日志" "提前进入下一轮"

echo "== C22 仅 17001 监听（0.0.0.0/[::]）：端口精确匹配不误伤，开关开/未设→照常 10s 提前 =="
for sw in 1 unset 0; do
    new_case "c22[开关=$sw]" "$sw"
    trans_503 1; ok_200 2; ok_200 default
    idle_progress default
    printf 'Netid State Recv-Q Send-Q Local Address:Port Peer Address:Port\nLISTEN 0 128 0.0.0.0:17001 0.0.0.0:*\nLISTEN 0 128 [::]:17001 [::]:*\n' >"$SB/ss_out"
    run_wait
    assert_eq "[$CUR_CASE] 返回值" 0 "$RC"
    assert_eq "[$CUR_CASE] POST 次数" 2 "$(calls 'curl start ')"
    if [ "$sw" != "0" ]; then
        assert_eq "[$CUR_CASE] 模拟时间(s)=10" 10 "$(cat "$SB/clock")"
        assert_eq "[$CUR_CASE] sleep 次数" 2 "$(calls 'sleep ')"
        assert_log_has "[$CUR_CASE] 提前进入下一轮" "提前进入下一轮"
        assert_log_absent "[$CUR_CASE] 无取消日志" "取消快速资格"
    else
        assert_eq "[$CUR_CASE] 模拟时间(s)=60" 60 "$(cat "$SB/clock")"
        assert_log_absent "[$CUR_CASE] 无快速重试日志" "快速重试"
    fi
done

echo "== C23 首次 POST 有效 503+service_transition 体但 api/curl 非零退出 → 不授予资格 =="
for sw in 1 unset; do
    new_case "c23[开关=$sw]" "$sw"
    trans_503 1; ok_200 2; ok_200 default
    idle_progress default
    printf '56\n' >"$SB/rc_start_1"
    run_wait
    assert_eq "[$CUR_CASE] 返回值" 0 "$RC"
    assert_eq "[$CUR_CASE] POST 次数" 2 "$(calls 'curl start ')"
    assert_eq "[$CUR_CASE] 模拟时间(s)" 60 "$(cat "$SB/clock")"
    assert_log_absent "[$CUR_CASE] 无快速重试日志" "快速重试"
done

echo "== C24 等待中 launch-progress 有效 idle 体但 api/curl 非零退出 → 取消快速资格 =="
for sw in 1 unset 0; do
    new_case "c24[开关=$sw]" "$sw"
    trans_503 1; ok_200 2; ok_200 default
    idle_progress default
    printf '56\n' >"$SB/rc_progress_default"
    run_wait
    assert_eq "[$CUR_CASE] 返回值" 0 "$RC"
    assert_eq "[$CUR_CASE] POST 次数" 2 "$(calls 'curl start ')"
    assert_eq "[$CUR_CASE] 模拟时间(s)" 60 "$(cat "$SB/clock")"
    if [ "$sw" != "0" ]; then
        assert_log_has "[$CUR_CASE] 取消日志" "取消快速资格"
        assert_log_absent "[$CUR_CASE] 无提前日志" "提前进入下一轮"
    else
        assert_log_absent "[$CUR_CASE] 无快速重试日志" "快速重试"
    fi
done

echo "== C25 第 10 秒双端口（127.0.0.1）才就绪：常规判据照常，开关开时第 5 秒快速检查不提前 =="
for sw in 1 unset; do
    new_case "c25[开关=$sw]" "$sw"
    trans_503 1; ok_200 default
    idle_progress default
    printf 'Netid State Recv-Q Send-Q Local Address:Port Peer Address:Port\n' >"$SB/ss_out_1"
    printf 'Netid State Recv-Q Send-Q Local Address:Port Peer Address:Port\nLISTEN 0 128 127.0.0.1:7001 0.0.0.0:*\nLISTEN 0 128 127.0.0.1:10010 0.0.0.0:*\n' >"$SB/ss_out_2"
    run_wait
    assert_eq "[$CUR_CASE] 返回值" 0 "$RC"
    assert_eq "[$CUR_CASE] POST 次数" 1 "$(calls 'curl start ')"
    assert_eq "[$CUR_CASE] 模拟时间(s)=10" 10 "$(cat "$SB/clock")"
    assert_eq "[$CUR_CASE] sleep 次数" 2 "$(calls 'sleep ')"
    assert_eq "[$CUR_CASE] ss 调用" 2 "$(calls 'ss ')"
    assert_eq "[$CUR_CASE] launch-progress 调用(第10秒端口就绪即停)" 1 "$(calls 'curl progress ')"
    assert_log_has "[$CUR_CASE] 端口就绪日志" "端口 7001+10010 已就绪"
    assert_log_absent "[$CUR_CASE] 无快速重试日志" "快速重试"
done

echo "== C26 不设开关（unset）默认开启：符合条件照常 10s 提前 =="
new_case c26 unset
trans_503 1; ok_200 2; ok_200 default
idle_progress default
run_wait
assert_eq "[$CUR_CASE] 返回值" 0 "$RC"
assert_eq "[$CUR_CASE] POST 次数" 2 "$(calls 'curl start ')"
assert_eq "[$CUR_CASE] 模拟时间(s)=10" 10 "$(cat "$SB/clock")"
assert_eq "[$CUR_CASE] sleep 次数" 2 "$(calls 'sleep ')"
assert_log_has "[$CUR_CASE] 提前进入下一轮" "提前进入下一轮"

# ---------- 汇总 ----------
echo
echo "断言总数：$RAN，失败：$FAILURES"
if [ "$FAILURES" -gt 0 ]; then
    echo "FAIL: 存在失败断言"
    exit 1
fi
echo "PASS: 全部通过"
