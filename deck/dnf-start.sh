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
#
# 日志： /tmp/dnf-start.log（本脚本）· /tmp/arad-web.log（ARADServer）
#        /tmp/dnf-start.log.chrome（浏览器自身输出）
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

cleanup(){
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

main(){
    # 单实例判定：防止旧实例把新实例刚起的服务端当成"游戏已退出"给收掉。
    # 用 pidfile 而不是 flock —— flock 的 fd 会被子进程（浏览器、xdotool 等）继承，
    # 主脚本退出后锁还被浏览器攥着，导致下次启动被误判为"已有实例"。
    PIDFILE=/tmp/dnf-start.pid
    if [ "$MODE" != "stop" ]; then
        if [ -f "$PIDFILE" ] && kill -0 "$(cat "$PIDFILE" 2>/dev/null)" 2>/dev/null; then
            echo "[dnf-start] 已有实例在运行（pid $(cat "$PIDFILE")）。要强制停：$0 --stop" >&2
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
                # 就绪判据（按上游基准文档 §6 的建议）：
                #   ① ss 里同时看到 7001 + 10010  ② launch-progress done=true
                # 不信 POST 的单次返回码：编排器的等待窗口可能比服务端完整加载更短，
                # 会出现"假超时"，但服务端其实还在加载 → 这时绝不能重启服务端。
                local code out body tries=0 ready=0
                while [ "$tries" -lt 20 ]; do
                    out=$(api POST /api/v1/actions/start-server '{}' 900)
                    code=$(printf '%s' "$out" | tail -1)
                    body=$(printf '%s' "$out" | head -n -1 | head -c 200)
                    [ "$code" = "200" ] && { ready=1; break; }
                    log "服务端 POST 返回 $code：$body（继续等待，不重启）"
                    # 假超时/转场：等服务端自己把端口拉起来
                    local w=0
                    while [ "$w" -lt 60 ]; do
                        sleep 5; w=$((w+5))
                        if ss -ltn 2>/dev/null | grep -qE '127\.0\.0\.1:7001 ' && \
                           ss -ltn 2>/dev/null | grep -qE '127\.0\.0\.1:10010 '; then
                            ready=1; log "端口 7001+10010 已就绪（POST 曾报错，但服务端起来了）"; break
                        fi
                        if api GET /api/v1/launch-progress 2>/dev/null | head -n -1 | grep -q '"done":true'; then
                            ready=1; log "launch-progress done=true"; break
                        fi
                    done
                    [ "$ready" = "1" ] && break
                    tries=$((tries+1))
                done
                touch /tmp/dnf-start.postdone
                if [ "$ready" != "1" ]; then log "服务端启动失败（已等 $((tries*65))s），放弃"; cleanup; exit 1; fi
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

trap cleanup EXIT INT TERM
main
