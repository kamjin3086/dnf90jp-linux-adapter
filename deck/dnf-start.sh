#!/usr/bin/env bash
# dnf-start.sh —— DNF 90JP(ARAD90) 启动入口（一个脚本，两种模式）
#
#   ⚠ 日常请通过下面的入口启动，不要手动跑这个文件（除排错外）：
#     · 游戏模式（推荐游玩）：Steam 里的非 Steam 快捷方式 → 本脚本【默认模式】
#         → 自动起服务端 + 自动启动客户端，十几秒后直接进游戏；退出游戏自动清理全部进程
#     · 桌面模式（管理/MOD）：桌面双击「DNF 90JP(ARAD90) 管理页」（= 本脚本 --web）
#         → 打开管理页，可勾选/构建 MOD、启动服务、启动游戏、看运行日志
#
# 用法： dnf-start.sh [--auto|--web]
#   --auto（默认）  : 无浏览器，直接起服务+客户端，进游戏（游戏模式用这个）
#   --web           : 只起服务端并打开管理页，由你在页面上点按钮（桌面模式用这个）
#
# 环境变量（一般不用设）：
#   ARAD_CONTAINER  podman（默认）| 留空则用本机 wine
#   ARAD_PREFIX     Wine prefix，默认 ~/.wine-90jp
#   WINE_CMD        非容器模式下的 wine 命令
#   DNF_TRACE=1     打开 shell trace
#   DNF_FAST_START_RETRY=0  可选禁用开关（默认开）：服务端启动等待的"快速重试"启发式，详见 wait_server_ready 注释
#   DNF_VIBRATION=0 禁用震动守护进程（默认 1=随本脚本自动启停 vibration/daemon.py）
#   VIB_PIDFILE     震动守护进程 pidfile，默认 /tmp/dnf-vibration.pid
#   VIB_LOG         震动守护进程日志，默认 /tmp/dnf-vibration.log
#
# 日志： /tmp/dnf-start.log（本脚本）· /tmp/arad-web.log（ARADServer）
#        /tmp/dnf-start.log.chrome（浏览器自身输出）· /tmp/dnf-vibration.log（震动守护进程）
set -u

REPO=$(cd "$(dirname "$0")/.." && pwd)
MODE="auto"
case "${1:-}" in
    --web|-w) MODE="web" ;;
    --auto|-a|"") MODE="auto" ;;
    --stop|-s) MODE="stop" ;;
    *) echo "用法: $0 [--auto|--web|--stop]" >&2; exit 2 ;;
esac

export ARAD_CONTAINER="${ARAD_CONTAINER:-podman}"
export ARAD_PREFIX="${ARAD_PREFIX:-$HOME/.wine-90jp}"
# wine 的 SNMP 取 MAC 会让客户端启动即崩（0xC0000005），这两个 DLL 必须禁掉。
# 必须「强制」注入（不能用 ${VAR:-default}）：Steam 自己可能带着 WINEDLLOVERRIDES 进来。
INHERITED_OVERRIDES="${WINEDLLOVERRIDES:-}"
export WINEDLLOVERRIDES="mscoree,mshtml=;inetmib1=d;snmpapi=d${INHERITED_OVERRIDES:+;$INHERITED_OVERRIDES}"
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
export DISPLAY="${DISPLAY:-:0}"
unset LD_PRELOAD   # Steam 塞进来的 32 位 overlay 对容器/wine 无益且刷屏

LOG=${DNF_START_LOG:-/tmp/dnf-start.log}
WEBLOG=${ARAD_WEB_LOG:-/tmp/arad-web.log}
URLFILE="$HOME/DNF90JP-管理页.txt"
CLIENT_TITLE='阿拉德'
SHIMDIR=/tmp/dnf-start-bin
CLEANED=0
KEEP=${DNF_KEEP_SERVER:-0}          # 1=游戏退出后保留服务端（下次秒进，占 ~2.6GB 内存）；默认 0=全停
ACTIVEFILE=/tmp/dnf-start.active    # 最近活动时间（空闲看门狗用）
IDLE_MIN=${DNF_IDLE_MIN:-30}        # 保留模式下空闲多少分钟后自动停
PROG_PID=""; PROG_FIFO=""
START_TS=$(date +%s)          # 本实例启动时刻
OUR_CID=""                    # 本实例认领的容器 ID（归属判定用）

log(){ printf '[%s] %s\n' "$(date '+%H:%M:%S')" "$*" >>"$LOG"; }
logsec(){ printf '\n[%s] ---------- %s ----------\n' "$(date '+%H:%M:%S')" "$*" >>"$LOG"; }

# ---- 进度窗（gamescope 里也能看到的 zenity 进度条）----
progress_start(){   # progress_start "<初始文字>"
    [ -n "$PROG_PID" ] && return 0
    command -v zenity >/dev/null 2>&1 || return 0
    PROG_FIFO="/tmp/dnf-start.pipe.$$"
    rm -f "$PROG_FIFO"
    mkfifo "$PROG_FIFO" 2>/dev/null || return 0
    zenity --progress --title="DNF 90JP(ARAD90)" --text="$1" --percentage=0 \
           --auto-kill --no-cancel --width=420 <"$PROG_FIFO" >/dev/null 2>&1 &
    PROG_PID=$!
    exec 9>"$PROG_FIFO" 2>/dev/null || { PROG_PID=""; return 0; }
    log "进度窗已打开"
}
progress_set(){     # progress_set <百分比> "<文字>"
    [ -n "$PROG_PID" ] || return 0
    printf '# %s\n%s\n' "$2" "${1:-0}" >&9 2>/dev/null || true
}
progress_stop(){
    [ -n "$PROG_PID" ] || return 0
    exec 9>&- 2>/dev/null || true
    kill "$PROG_PID" 2>/dev/null
    wait "$PROG_PID" 2>/dev/null
    rm -f "$PROG_FIFO"
    PROG_PID=""; PROG_FIFO=""
    log "进度窗已关闭"
}
touch_active(){ date +%s >"$ACTIVEFILE" 2>/dev/null || true; }

make_xdg_shim(){
    mkdir -p "$SHIMDIR"
    cat >"$SHIMDIR/xdg-open" <<'SH'
#!/bin/sh
L=${DNF_START_LOG:-/tmp/dnf-start.log}
printf '[%s] [xdg-open] 调用: %s\n' "$(date '+%H:%M:%S')" "$*" >>"$L"
/usr/bin/xdg-open "$@" >>"$L.chrome" 2>&1
rc=$?
printf '[%s] [xdg-open] 返回: %s（浏览器输出见 %s.chrome）\n' "$(date '+%H:%M:%S')" "$rc" "$L" >>"$L"
exit $rc
SH
    chmod +x "$SHIMDIR/xdg-open"
}

sync_xauth(){
    local src=""
    if [ -n "${XAUTHORITY:-}" ] && [ -r "${XAUTHORITY}" ]; then src="$XAUTHORITY"; else
        for f in /run/user/"$(id -u)"/xauth_*; do [ -r "$f" ] && { src="$f"; break; }; done
    fi
    if [ -n "$src" ]; then
        cp -f "$src" "$HOME/.Xauthority" 2>/dev/null && chmod 600 "$HOME/.Xauthority" 2>/dev/null
        log "X 授权同步: $src"
    fi
}

env_dump(){
    logsec "环境"
    log "模式=$MODE  REPO=$REPO"
    log "ARAD_PREFIX=$ARAD_PREFIX  CONTAINER=${ARAD_CONTAINER:-<none>}"
    log "DISPLAY=${DISPLAY:-<empty>}  XAUTHORITY=${XAUTHORITY:-<empty>}  WAYLAND_DISPLAY=${WAYLAND_DISPLAY:-<empty>}"
    log "XDG_SESSION_TYPE=${XDG_SESSION_TYPE:-<empty>}  XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-<empty>}"
    log "USER=${USER:-<empty>}  HOME=$HOME"
    log "SteamAppId=${SteamAppId:-<empty>}  SteamGameId=${SteamGameId:-<empty>}"
    log "WINEDLLOVERRIDES 继承值: ${INHERITED_OVERRIDES:-<empty>}"
    log "WINEDLLOVERRIDES 最终值: $WINEDLLOVERRIDES"
    log "gamescope 进程=$(pgrep -x gamescope 2>/dev/null | wc -l)  steam 进程=$(pgrep -x steam 2>/dev/null | wc -l)"
    log "X 探测: $(timeout 5 xdotool getdisplaygeometry 2>&1 | head -1)"
    log "已有容器: $(podman ps -a --format '{{.Names}}({{.Status}})' 2>/dev/null | tr '\n' ' ')"
}

# 容器是不是本实例起来的？避免"旧实例收尾"把新实例刚起的服务端关掉
container_is_ours(){
    # 归属判定：只认"本实例启动时记录下来的那个容器 ID"。
    # 别的实例后来重建过容器（ID 变了）→ 不是我的 → 收尾时不去停它，避免互相踩。
    [ -n "${OUR_CID:-}" ] || return 1
    local cur
    cur=$(podman inspect arad-web-srv --format '{{.Id}}' 2>/dev/null)
    [ -n "$cur" ] && [ "$cur" = "$OUR_CID" ]
}

client_window(){ xdotool search --name "$CLIENT_TITLE" 2>/dev/null | head -1; }
client_proc(){ pgrep -f 'ARAD[.]exe' 2>/dev/null | head -1; }
browser_alive(){ pgrep -f 'chrome|chromium' >/dev/null 2>&1 && echo yes || echo no; }

api(){  # api METHOD PATH [BODY] [TIMEOUT] → stdout 响应体 + 末行 http code
    local m=$1 p=$2 body=${3:-} tmo=${4:-20}
    local args=(-s -X "$m" -H "X-ARAD-Session: $TOKEN" -H "Origin: http://127.0.0.1:$PORT" -w '\n%{http_code}')
    [ -n "$body" ] && args+=(-H 'Content-Type: application/json' -d "$body")
    curl -m "$tmo" "${args[@]}" "http://127.0.0.1:$PORT$p"
}

state_line(){
    printf '容器=%s 端口=%s 管理页HTTP=%s 窗口=%s 客户端pid=%s' \
        "$(podman ps -q -f name=arad-web-srv 2>/dev/null | grep -q . && echo up || echo down)" \
        "${PORT:-?}" \
        "$([ -n "${PORT:-}" ] && curl -s -o /dev/null -m 3 -w '%{http_code}' "http://127.0.0.1:$PORT/" 2>/dev/null || echo -)" \
        "$([ -n "$(client_window)" ] && echo yes || echo no)" \
        "$(client_proc | sed 's/^$/-/')"
}

# ---- 震动守护进程（vibration/daemon.py，DNF_VIBRATION=0 禁用）----
# 任何缺文件/失败都只写日志并跳过，绝不阻断游戏启动。
# 日志只记 pid/状态，不输出管理页 token。
vibration_start(){
    local pidfile="${VIB_PIDFILE:-/tmp/dnf-vibration.pid}"
    local vlog="${VIB_LOG:-/tmp/dnf-vibration.log}"
    if [ "${DNF_VIBRATION:-1}" = "0" ]; then
        log "振动守护进程跳过启动：DNF_VIBRATION=0"
        return 0
    fi
    if [ ! -f "$REPO/vibration/daemon.py" ]; then
        log "振动守护进程脚本不存在，跳过启动: $REPO/vibration/daemon.py"
        return 0
    fi
    if ! command -v python3 >/dev/null 2>&1; then
        log "振动守护进程跳过启动：找不到 python3"
        return 0
    fi
    vibration_stop   # 幂等：先停旧实例再起新的
    # 不用 setsid：它 fork 后 $! 会对不上常驻的 python 进程，pidfile 必须是真实 python PID
    nohup python3 "$REPO/vibration/daemon.py" --log-file "$vlog" >/dev/null 2>&1 &
    local pid=$!
    printf '%s\n' "$pid" >"$pidfile"
    log "振动守护进程已启动 pid=$pid"
}

vibration_stop(){
    local pidfile="${VIB_PIDFILE:-/tmp/dnf-vibration.pid}"
    local pid=""
    [ -f "$pidfile" ] || return 0
    pid=$(cat "$pidfile" 2>/dev/null)
    # 只认纯数字 PID（≤9 位防溢出）；空/非数字一律忽略，避免错杀
    case "$pid" in
        ''|*[!0-9]*|??????????*)
            log "振动守护进程 pidfile 内容无效，已忽略: $pidfile"
            rm -f "$pidfile"
            return 0 ;;
    esac
    pid=$((10#$pid))   # 归一化前导 0，保证 kill 按十进制解释
    # 0/1 与自身 PID 绝不能 kill（kill 0 会打中本脚本所在进程组）
    if [ "$pid" -le 1 ] || [ "$pid" = "$$" ]; then
        log "振动守护进程 pidfile PID 不可用（$pid），已忽略: $pidfile"
        rm -f "$pidfile"
        return 0
    fi
    # PID 复用保护：pidfile 里的 PID 可能已被无关进程复用；命令行不含
    # vibration/daemon.py 时只清 pidfile、不 kill（/proc 不可读时退回原逻辑）。
    if [ -r "/proc/$pid/cmdline" ] && \
       ! tr '\0' ' ' 2>/dev/null <"/proc/$pid/cmdline" | grep -qF "vibration/daemon.py"; then
        log "振动守护进程 PID 已被其它进程复用（$pid），跳过 kill 并清理 pidfile: $pidfile"
        rm -f "$pidfile"
        return 0
    fi
    # 先 SIGTERM 并最多等 2 秒，给 daemon 走优雅收尾（停马达 + 关 fd）；
    # 不能立刻 kill -9：非子进程时 wait 会立即返回（127），过早 SIGKILL 会跳过马达复位。
    kill "$pid" 2>/dev/null || true
    local i=0
    while [ "$i" -lt 40 ] && kill -0 "$pid" 2>/dev/null; do sleep 0.05; i=$((i+1)); done
    if kill -0 "$pid" 2>/dev/null; then kill -9 "$pid" 2>/dev/null || true; fi
    wait "$pid" 2>/dev/null || true   # 仅回收已死子进程；非子进程立即返回
    rm -f "$pidfile"
    log "振动守护进程已停止 pid=$pid"
}

cleanup(){
    vibration_stop
    [ "$CLEANED" = "1" ] && return 0
    CLEANED=1
    progress_stop
    logsec "收尾"
    # FORCE_STOP=1（--stop / 空闲看门狗）：用户明确要停，直接停，不做归属判断
    if [ "${FORCE_STOP:-0}" != "1" ] && ! container_is_ours; then
        log "当前容器不是本实例启动的（或已不存在），跳过停止，避免打扰其它实例"
        [ -f "${PIDFILE:-/tmp/dnf-start.pid}" ] && [ "$(cat "${PIDFILE:-/tmp/dnf-start.pid}" 2>/dev/null)" = "$$" ] && rm -f "${PIDFILE:-/tmp/dnf-start.pid}"
        log "已退出"
        return 0
    fi
    ( cd "$REPO" && bash tools/web/arad-web.sh down ) >>"$LOG" 2>&1
    podman rm -f arad-web-srv >>"$LOG" 2>&1 || true
    log "收尾后: 容器=$(podman ps -a --format '{{.Names}}' 2>/dev/null | tr '\n' ' ') 端口数=$(ss -ltn 2>/dev/null | grep -cE ':7001|:10010')"
    [ -f "${PIDFILE:-/tmp/dnf-start.pid}" ] && [ "$(cat "${PIDFILE:-/tmp/dnf-start.pid}" 2>/dev/null)" = "$$" ] && rm -f "${PIDFILE:-/tmp/dnf-start.pid}"
    log "已退出"
}

start_aradserver(){
    if podman ps -q -f name=arad-web-srv 2>/dev/null | grep -q .; then
        OUR_CID=$(podman inspect arad-web-srv --format '{{.Id}}' 2>/dev/null)
        log "ARADServer 已在运行，复用（认领 ${OUR_CID:0:12}…）"
    else
        podman rm -f arad-web-srv >>"$LOG" 2>&1 || true
        sync_xauth
        : >"$WEBLOG"
        log "启动 ARADServer"
        ( cd "$REPO" && bash tools/web/arad-web.sh up ) >>"$LOG" 2>&1
        log "arad-web.sh up 返回 rc=$?；容器=$(podman ps -a --format '{{.Names}}({{.Status}})' 2>/dev/null | tr '\n' ' ')"
        local cenv="" t=0
        while [ "$t" -lt 10 ]; do
            cenv=$(podman inspect arad-web-srv --format '{{range .Config.Env}}{{println .}}{{end}}' 2>/dev/null)
            printf '%s' "$cenv" | grep -qa '^WINEDLLOVERRIDES=' && break
            sleep 2; t=$((t+1))
        done
        OUR_CID=$(podman inspect arad-web-srv --format '{{.Id}}' 2>/dev/null)
        log "认领容器: ${OUR_CID:0:12}…"
        log "容器内 $(printf '%s' "$cenv" | grep -a '^WINEDLLOVERRIDES=' || echo 'WINEDLLOVERRIDES=<取不到>')"
        log "容器内 $(printf '%s' "$cenv" | grep -a '^DISPLAY=' || echo 'DISPLAY=<取不到>')"
    fi

    # 等管理页端口 + token
    PORT=""; TOKEN=""; local i=0
    while [ "$i" -lt 90 ]; do
        PORT=$(grep -ahoE 'http://127\.0\.0\.1:[0-9]+' "$WEBLOG" "$LOG" 2>/dev/null | tail -1 | grep -oE '[0-9]+$')
        TOKEN=$(grep -ahoE '#[a-f0-9]{64}' "$WEBLOG" "$LOG" 2>/dev/null | tail -1 | tr -d '#')
        [ -n "$PORT" ] && [ -n "$TOKEN" ] && break
        sleep 2; i=$((i+1))
    done
    if [ -z "$PORT" ] || [ -z "$TOKEN" ]; then
        log "管理页没起来（等 $((i*2))s）。容器日志尾部："
        podman logs --tail 20 arad-web-srv >>"$LOG" 2>&1
        return 1
    fi
    printf 'http://127.0.0.1:%s/#%s\n' "$PORT" "$TOKEN" >"$URLFILE"
    log "管理页端口 $PORT（完整 URL 见 $URLFILE）"
    log "HTTP 自测 127.0.0.1=$([ -n "$PORT" ] && curl -s -o /dev/null -m 5 -w '%{http_code}' "http://127.0.0.1:$PORT/" || echo -)"
    return 0
}

open_web(){
    # arad-web.sh 自己会 xdg-open 打开管理页；这里只在它没打开时兜底，避免开两个标签页
    log "管理页：http://127.0.0.1:$PORT/#<token>（浏览器应已自动打开；没开就用 $URLFILE 里的完整 URL）"
}

need_web_setup(){   # 首次使用（未授权/未选客户端目录）必须先走页面
    local b; b=$(api GET /web/v1/bootstrap | head -n -1)
    echo "$b" | grep -q '"acknowledged":true' && echo "$b" | grep -q '"client_selected":true'
}

wait_window(){   # wait_window <最多秒数>
    local limit=$1 win="" waited=0 missing=0
    while [ "$waited" -lt "$limit" ]; do
        sleep 3; waited=$((waited+3))
        win=$(client_window)
        [ -n "$win" ] && { echo "$win"; return 0; }
        local cp; cp=$(client_proc)
        [ -n "$cp" ] && { echo "(pid:$cp)"; return 0; }
        if podman ps -q -f name=arad-web-srv 2>/dev/null | grep -q .; then missing=0; else
            missing=$((missing+1)); log "容器不见了（第 $missing 次）| $(state_line)"
            [ "$missing" -ge 3 ] && return 1
        fi
        [ $((waited % 30)) -eq 0 ] && log "等待 ${waited}s | $(state_line)"
    done
    return 1
}

# ---- 快速重试（DNF_FAST_START_RETRY，默认开，设 0 禁用）的只读判据 ----
# 快速重试只是启发式优化，不是接受契约：判据缺失/不确定时一律放弃提前、回退常规等待；
# 服务端是否就绪最终仍以 wait_server_ready 的常规判据（上游基准文档 §6）为准。

is_service_transition_resp(){   # stdin=POST 响应体；rc0 = 完整合法 JSON 且 error.code 精确为 service_transition
    python3 -c '
import json,sys
try:
    d=json.load(sys.stdin)
except Exception:
    sys.exit(1)
e=d.get("error") if isinstance(d,dict) else None
sys.exit(0 if isinstance(e,dict) and e.get("code")=="service_transition" else 1)
'
}

is_idle_progress_resp(){   # stdin=launch-progress 响应体；rc0 = 合法 JSON 对象且 running/done 严格都是布尔 false
    python3 -c '
import json,sys
try:
    d=json.load(sys.stdin)
except Exception:
    sys.exit(1)
if not isinstance(d,dict):
    sys.exit(1)
sys.exit(0 if d.get("running") is False and d.get("done") is False else 1)
'
}

wait_server_ready(){   # POST start-server 并等待服务端就绪；rc0=就绪；全局 SERVER_TRIES=外层轮数（失败日志用）
    # 就绪判据（按上游基准文档 §6 的建议）：
    #   ① ss 里同时看到 7001 + 10010  ② launch-progress done=true
    # 不信 POST 的单次返回码：编排器的等待窗口可能比服务端完整加载更短，
    # 会出现"假超时"，但服务端其实还在加载 → 这时绝不能重启服务端。
    #
    # DNF_FAST_START_RETRY=0 可禁用（默认开）：仅当首次 POST 的 api/curl 退出码为 0、返回 503
    # 且完整 JSON error.code 精确为 service_transition 时授予"快速资格"——在已有等待
    # 循环的第 5、10 秒各做一次只读检查（复用当轮已查的 ss / launch-progress 结果，
    # 不额外调用、不额外 POST），两次都确认"未转场且未起"（launch-progress 的 api/curl
    # 退出码为 0 且 HTTP 200、running/done 严格都是布尔 false；ss 查询成功且任意本地
    # 地址——127.0.0.1/0.0.0.0/*/[::] 等——均未监听 7001/10010 精确端口，17001 不误伤）
    # → 提前进入外层下一轮 POST。
    # 这是启发式优化而非接受契约：任何一次检查缺失/不确定、ss 失败、api/curl 非零退出、
    # 任一本地地址出现 7001/10010、running=true，都取消本次快速资格，保留常规判据与
    # 常规等待，本次启动不再提前重试；done=true（及 127.0.0.1 双端口）命中的是原就绪
    # 判据、优先于快速重试（循环内先判就绪、后判快速）；不增加重试上限、不改变其他流程。
    local fast_on=0 fast_eligible=0 fast_ok=0
    [ "${DNF_FAST_START_RETRY:-1}" != "0" ] && fast_on=1
    local code out body tries=0 ready=0
    SERVER_TRIES=0
    while [ "$tries" -lt 20 ]; do
        # api() 是 curl：可能非零退出仍输出有效响应体和 HTTP 码；退出码非零一律禁止快速重试（常规路径不变）
        local post_rc=0
        out=$(api POST /api/v1/actions/start-server '{}' 900) || post_rc=$?
        code=$(printf '%s' "$out" | tail -1)
        body=$(printf '%s' "$out" | head -n -1 | head -c 200)
        [ "$code" = "200" ] && { ready=1; break; }
        log "服务端 POST 返回 $code：$body（继续等待，不重启）"
        # 快速资格只由首次 POST 的 503+service_transition 授予（api/curl 须成功退出）；用掉或取消后不再授予
        if [ "$fast_on" = "1" ] && [ "$tries" = "0" ] && [ "$post_rc" = "0" ] && [ "$code" = "503" ] && \
           printf '%s' "$out" | head -n -1 | is_service_transition_resp; then
            fast_eligible=1
        fi
        # 假超时/转场：等服务端自己把端口拉起来
        local w=0
        while [ "$w" -lt 60 ]; do
            sleep 5; w=$((w+5))
            # 每轮只查一次 ss、一次 launch-progress，结果复用（避免重复调用）；
            # ss 的失败用 rc 显式判断，不让管道掩盖（快速检查需要知道 ss 是否查询成功）。
            local ss_out="" ss_rc=0 p7001=0 p10010=0 port_seen=0
            ss_out=$(ss -ltn 2>/dev/null) || ss_rc=$?
            if [ "$ss_rc" = "0" ]; then
                printf '%s\n' "$ss_out" | grep -qE '127\.0\.0\.1:7001 ' && p7001=1
                printf '%s\n' "$ss_out" | grep -qE '127\.0\.0\.1:10010 ' && p10010=1
                # 快速重试否决用：任意本地地址（127.0.0.1/0.0.0.0/*/[::] 等）绑定 7001 或
                # 10010 都算"端口已出现"，任一次出现即取消；端口须冒号起、非数字或行尾止，
                # 精确匹配，17001/70010 不误伤。（常规就绪判据仍只认 127.0.0.1，保持不变）
                printf '%s\n' "$ss_out" | grep -qE ':7001([[:space:]]|$)' && port_seen=1
                printf '%s\n' "$ss_out" | grep -qE ':10010([[:space:]]|$)' && port_seen=1
            fi
            if [ "$p7001" = "1" ] && [ "$p10010" = "1" ]; then
                ready=1; log "端口 7001+10010 已就绪（POST 曾报错，但服务端起来了）"; break
            fi
            local prog_raw="" prog_code="" prog_body="" prog_rc=0
            prog_raw=$(api GET /api/v1/launch-progress 2>/dev/null) || prog_rc=$?
            prog_code=$(printf '%s' "$prog_raw" | tail -1)
            prog_body=$(printf '%s' "$prog_raw" | head -n -1)
            if printf '%s' "$prog_body" | grep -q '"done":true'; then
                ready=1; log "launch-progress done=true"; break
            fi
            if [ "$fast_eligible" = "1" ] && [ "$w" -le 10 ]; then
                # 否决条件：ss 查询失败、任意本地地址出现 7001/10010、progress 的 api/curl
                # 非零退出或响应不确定，任一命中即取消（done=true/双端口就绪已在上方先判）
                if [ "$ss_rc" = "0" ] && [ "$port_seen" = "0" ] && \
                   [ "$prog_rc" = "0" ] && [ "$prog_code" = "200" ] && \
                   printf '%s' "$prog_body" | is_idle_progress_resp; then
                    fast_ok=$((fast_ok+1))
                    if [ "$fast_ok" = "2" ]; then
                        log "快速重试：第 5/10 秒两次只读检查均未转场且端口未起，提前进入下一轮 POST（启发式，非接受契约）"
                        fast_eligible=0
                        break
                    fi
                else
                    fast_eligible=0
                    log "快速重试：第 ${w} 秒只读检查不满足，取消快速资格，按常规等待（启发式，非接受契约）"
                fi
            fi
        done
        fast_eligible=0   # 资格只在首轮等待内有效：用掉或取消后，本次启动不再提前重试
        [ "$ready" = "1" ] && break
        tries=$((tries+1))
    done
    SERVER_TRIES=$tries
    [ "$ready" = "1" ]
}

main(){
    # 单实例判定：防止旧实例把新实例刚起的服务端当成"游戏已退出"给收掉。
    # 用 pidfile 而不是 flock —— flock 的 fd 会被子进程（浏览器、xdotool 等）继承，
    # 主脚本退出后锁还被浏览器攥着，导致下次启动被误判为"已有实例"。
    PIDFILE=/tmp/dnf-start.pid
    if [ "$MODE" != "stop" ]; then
        if [ -f "$PIDFILE" ] && kill -0 "$(cat "$PIDFILE" 2>/dev/null)" 2>/dev/null; then
            echo "[dnf-start] 已有实例在运行（pid $(cat "$PIDFILE")）。要强制停：$0 --stop" >&2
            trap - EXIT INT TERM   # 不触发本实例的 cleanup（否则会停掉运行中实例的 daemon/服务）
            exit 0
        fi
        printf '%s\n' "$$" >"$PIDFILE"
    fi

    if [ -s "$LOG" ]; then
        mv -f "$LOG" "$LOG.prev" 2>/dev/null
        [ -f "$LOG.chrome" ] && mv -f "$LOG.chrome" "$LOG.chrome.prev" 2>/dev/null
    fi
    if [ "$MODE" = "stop" ]; then
        FORCE_STOP=1
        : >"$LOG"
        logsec "手动停止（--stop）"
        rm -f "$ACTIVEFILE"
        cleanup
        exit 0
    fi
    : >"$LOG"
    [ "${DNF_TRACE:-0}" = "1" ] && set -x
    touch_active
    logsec "启动 DNF 90JP(ARAD90) 模式=$MODE $(date '+%F %T')"
    make_xdg_shim
    sync_xauth
    export PATH="$SHIMDIR:$PATH"
    env_dump

    logsec "1. ARADServer"
    start_aradserver || { cleanup; exit 1; }
    vibration_start

    if [ "$MODE" = "web" ]; then
        logsec "2. Web 模式：打开管理页，等你点按钮"
        open_web
        log "提示：页面上可做 授权/选客户端目录/MOD 勾选与构建/启动服务/启动游戏/看日志"
        if ! wait_window 1800 >/dev/null; then log "30 分钟未等到游戏窗口，收尾"; exit 0; fi
        log "游戏窗口出现，进入游玩 | $(state_line)"
    else
        logsec "2. Auto 模式：直接起服务 + 客户端（不开浏览器）"
        if ! need_web_setup; then
            log "首次使用（未授权或未选客户端目录）→ 退回 web 流程"
            open_web
            if ! wait_window 1800 >/dev/null; then log "未等到游戏窗口，收尾"; exit 0; fi
            log "游戏窗口出现，进入游玩 | $(state_line)"
        else
            if ss -ltn 2>/dev/null | grep -qE '127\.0\.0\.1:7001 '; then
                log "服务端已在运行（热启动），直接起客户端"
                progress_start "服务端已就绪，正在启动游戏客户端…"
                progress_set 60 "启动客户端…"
            else
                log "启动服务端（约 1~2 分钟，前台等待）"
                progress_start "正在启动服务端…（首次/冷启动约 1~2 分钟）"
                # 后台只做只读进度播报，且显式清掉 EXIT trap，避免误触发收尾
                ( trap - EXIT INT TERM
                  while [ ! -f /tmp/dnf-start.postdone ]; do
                      sleep 15
                      api GET /api/v1/launch-progress 2>/dev/null | head -n -1 | python3 -c '
import json,sys
try:
    d=json.load(sys.stdin)
except Exception:
    sys.exit(0)
if d.get("running"):
    pct = d.get("percent", 0)
    print("[progress]", d.get("phase",""), str(pct)+"%", str(d.get("detail",""))[:44], flush=True)
    print("PCT|%s|%s|%s" % (pct, d.get("phase",""), str(d.get("detail",""))[:60]), flush=True)
' | while IFS= read -r line; do
    case "$line" in
        PCT\|*) IFS='|' read -r _ p9 t9 d9 <<<"$line"; progress_set "$p9" "$t9 $d9" ;;
        *) log "$line" ;;
    esac
done
                  done ) &
                rm -f /tmp/dnf-start.postdone
                local server_ready=0
                if wait_server_ready; then server_ready=1; fi
                touch /tmp/dnf-start.postdone
                if [ "$server_ready" != "1" ]; then log "服务端启动失败（已等 $((SERVER_TRIES*65))s），放弃"; cleanup; exit 1; fi
                log "服务端就绪"
            fi
            local acc body code2
            acc=$(api GET /api/v1/standalone/account | head -n -1)
            body=$(printf '%s' "$acc" | python3 -c 'import json,sys;d=json.load(sys.stdin);print(json.dumps({"expected_account":d["account"],"expected_scope":d["scope"]}))' 2>/dev/null)
            log "启动客户端"
            local code2 out2 tries2=0
            while [ "$tries2" -lt 12 ]; do
                out2=$(api POST /api/v1/actions/start-client "$body" 600)
                code2=$(printf '%s' "$out2" | tail -1)
                [ "$code2" = "200" ] && break
                log "客户端启动返回 $code2：$(printf '%s' "$out2" | head -n -1 | head -c 200)（5s 后重试 $((tries2+1))/12）"
                sleep 5; tries2=$((tries2+1))
            done
            log "客户端 POST 返回 $code2"
            progress_set 80 "客户端已启动，等待游戏窗口…"
            if ! wait_window 600 >/dev/null; then log "10 分钟内没等到游戏窗口，收尾"; exit 0; fi
            progress_set 100 "游戏窗口已出现"
            progress_stop
            log "游戏窗口出现，进入游玩 | $(state_line)"
        fi
    fi

    logsec "3. 游玩中，等客户端退出"
    local gone=0 waited=0
    while [ "$waited" -lt 43200 ]; do
        sleep 5; waited=$((waited+5))
        touch_active
        if [ -n "$(client_window)" ] || [ -n "$(client_proc)" ]; then gone=0; else
            gone=$((gone+1)); [ "$gone" -ge 2 ] && { log "游戏已退出"; break; }
        fi
        [ $((waited % 300)) -eq 0 ] && log "游玩中 ${waited}s | $(state_line)"
    done
    sleep 3

    if [ "$KEEP" = "1" ] && podman ps -q -f name=arad-web-srv 2>/dev/null | grep -q .; then
        CLEANED=1          # 阻止 trap 去停服务
        progress_stop
        logsec "保留服务端（下次启动可秒进）"
        log "下次点快捷方式：跳过约 1~2 分钟的服务端加载，只起客户端"
        log "手动停止：bash $REPO/deck/dnf-start.sh --stop   或管理页「停止全部」"
        log "${IDLE_MIN} 分钟内无活动将自动停止服务"
        # 空闲看门狗：与脚本脱离进程组，Steam 退出本脚本也不会带走它
        setsid bash -c '
            me="$1"; active="$2"; mins="$3"
            while sleep 60; do
                [ -e "$active" ] || exit 0
                now=$(date +%s); last=$(date -r "$active" +%s 2>/dev/null || echo 0)
                if [ $((now - last)) -gt $((mins * 60)) ]; then
                    FORCE_STOP=1 bash "$me" --stop >/dev/null 2>&1
                    exit 0
                fi
            done
        ' _ "$REPO/deck/dnf-start.sh" "$ACTIVEFILE" "$IDLE_MIN" >/dev/null 2>&1 &
        exit 0
    fi
    progress_stop
    exit 0
}

# 仅在直接执行时跑主流程；被 source（如 tests/ 离线回归测试）时只加载函数与变量
if [ "${BASH_SOURCE[0]:-}" = "$0" ]; then
    trap cleanup EXIT INT TERM
    main
fi
