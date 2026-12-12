> **2026-12-12 更新**：方案已切换为官方网页登录版（见 `web-launcher-20261212.md` 与 README）。
> 本文保留无头路线的完整细节（游戏模式接法、存档备份、崩溃恢复等大多与具体启动器无关，仍适用）。

# Steam Deck 集成方案（2026-12-11 验收后）

前置结论：G1/G2 已验证「Linux 无头控制面 + Wine 托管 Windows 二进制」路线可跑通
`启动 → MOD 就绪 → 游戏服务 → 客户端 → 角色选择页`，本文档给出固化组件、验收数据与 Deck 集成方式。

## 1. 固化组件

**`tools/headless/arad.sh`** — 单文件守护/编排脚本（bash + curl + python3）：

| 子命令 | 行为 |
|---|---|
| `up` | 幂等全链：Xvfb 保障 → control 启动/复用（探测 `native-control.json` DPAPI 令牌 + presence 保活）→ client-directory → MOD rescan/selection（仅当 `mod-config/*/plans` 无 `input_key==target_revision` 计划时才 build，且先停服）→ start-server → start-game → 自动推进到角色页 |
| `down` | stop-game → control `shutdown` → 残留进程清理（`[a]rad-login` 等模式）→ 端口 7001/10010/17681 校验归零 |
| `status` | login/game/client 运行态 + pid + 账号 |
| `restart` | down + up |

配置头全部支持环境变量覆盖：`ARAD`（工作根）、`ARAD_PREFIX`、`ARAD_CLIENT_DIR`、`ARAD_DISPLAY`、`ARAD_LOG`、`ARAD_ENVF`、`ARAD_DPAPI_TOOL`。

关键实现事实（均有运行证据）：
- presence GET SSE 保活必须常驻（循环重连，`setsid` 脱离调用者进程组），否则 control 判无桌面自退。
- 令牌每次 `up` 从 `native-control.json`（DPAPI）重解密，control 重启后端口/令牌自动刷新写入 `$ENVF`。
- MOD build 只能在服务停止时执行；`preflight.target_revision` 与 plans 目录 `input_key` 比对实现幂等跳过。
- start-server 是同步接口（返回即就绪）；start-game 返回时客户端已过初始退出窗口。
- 客户端在选区页 5 分钟无操作会干净自退（exit 0）；推进序列 = 窗口出现后 `space`（选区→频道）→ `Return`（频道→角色）。角色页对无角色账号空间键无副作用。
- 0 角色时 bridge 自动登录只推进到频道页（`selected=0`），首次建角仍需真实输入层（见 §5）。

## 2. 端到端验收数据（2026-12-11，本机 Wine 11.21 Staging，Xvfb :79）

| 步骤 | 耗时 |
|---|---|
| `down`（含端口释放校验） | ~15 s |
| `up` 至服务 + 客户端进程全部 running（MOD 已 build 的热路径） | **35 s** |
| 自动推进到角色选择页 | +~26 s（缓存冷时游戏窗口本身需 2–3 min PVF 加载；`advance_client` 轮询窗口最多 7.5 min） |
| 全冷（首次 MOD build 后首次起服） | 约 6–8 min（一次性） |

内存 RSS：arad-control ≈0.1 GB，arad-login ≈0.04 GB，arad-game ≈1.85 GB，ARAD.exe 客户端 ≈1.15 GB，**合计约 3.2–3.5 GB**（Deck 16 GB 富余）。

端口：7001(login)、10010(game)、17681(game GM/TLS，随 control 会话变化，仅回环)。全部绑定 127.0.0.1。

验收截图：`.analysis/impl-20261211/shots/g2-fresh.png`（选区页，冷启动）、`g4-lobby.png`（频道页）、`g4-char5.png`（角色选择 0/128）。

## 3. Deck 集成

### 3.1 一次性部署（桌面模式）
1. 拷贝整个工作根（Wine prefix + `启动器/` + `数据库/` + 客户端目录 + `tools/headless/`）到 Deck，路径写入 `arad.sh` 配置头或环境变量。
2. 依赖：`wine64`（≥ wine 11 staging 兼容构建）、`Xvfb`、`xdotool`、`curl`、`python3`。Deck 上可用 `proton` 发行版 wine 或 `wine-staging`（-flatpak 亦可，需能挂 prefix 路径）。
3. `arad-control.exe` 用打过 7 字节补丁的测试副本（补丁仅放宽 headless 下 identity 空值比较，不改认证与存档语义；原版文件保持原样，见 `G1-RUNLOG.md`）。
4. 首跑 `arad.sh up` 完成首次 MOD build（一次性 6–8 min）；随后 `down`。

### 3.2 游戏模式一键启动（推荐：非 Steam 程序包装）
游戏模式应用需在前台 compositor 上出窗口，两种接法：

**A. 全屏 Wine 窗口直接进游戏模式**（首选，改动最小）
把游戏模式启动命令设为包装脚本：
```sh
#!/bin/sh
export ARAD_DISPLAY=:0          # gamescope/XWayland 显示
~/tools/headless/arad.sh up &
# 等窗口出现后交给 WM 全屏（Deck 游戏模式自动聚焦新窗口）
wait_for_window() { for i in $(seq 1 120); do \
  W=$(xdotool search --name 阿拉德 2>/dev/null|head -1); [ -n "$W" ] && return 0; sleep 5; done; }
wait_for_window
~/tools/headless/arad.sh down   # 窗口关闭后级联清理
```
添加为「非 Steam 程序」，Steam 会把它当游戏进程管理（前台 + 控制器输入 + 结束后清理）。

**B. systemd user 服务**（服务器常驻、按键只拉客户端的场合）
`~/.config/systemd/user/arad.service`：`ExecStart=…/arad.sh up`、`ExecStop=…/arad.sh down`、`Type=oneshot`+`RemainAfterExit=yes`。游戏模式快捷方式只做 `systemctl --user start arad`。注意 Steam 游戏模式默认不启动用户 systemd 交互实例，需 `loginctl enable-linger`。

### 3.3 输入
- 游戏窗口接受标准 XKB keysym 输入（xdotool 验证）；Steam Deck 手柄按桌面惯例映射键鼠即可。
- **已知怪癖**：创建角色面板按钮对 XTEST 点击不响应（E4 结论，需 scancode 级注入或真实前端）。首次建角建议在桌面模式用键鼠完成一次；之后日常 `up` 直接到角色页选角进入游戏。
- 已建角色的存档在 `数据库/arad.sqlite3`（WAL），与 VM 存档互不迁移（identity 绑定见 G1 报告）。

### 3.4 存档备份与恢复
- 停机点（`down` 已做 WAL checkpoint）后 `rsync` 备份 `数据库/` 整个目录即可完整还原（含 state/launcher、mod-config plans）。
- 恢复后直接 `up`；若换机（新 DPAPI）用 `tools/wine_dpapi_decrypt.py` 重新取令牌即可（脚本自动做）。

### 3.5 崩溃恢复
- control 崩溃：`up` 探测 `$ENVF` 中的 EP 失败即自动重启 control 并续跑，无需手工清理。
- 半死进程：`down` 无条件 `pkill` 残留 + 端口校验，任何状态下 `down && up` 都能回到已知-good 状态（验收即如此跑通）。
- 若 7001/10010 被上一代残留占用导致 GM 证书不匹配（x509 unknown authority），本质是旧 game 进程未退，`down` 的清理已覆盖。

## 4. 剩余开放项（不阻塞一键流程）
1. 创建角色输入的 scancode 注入方案（或引导用户桌面模式首建）。
2. `mods/unified/prepare` 字段名（`build` 可直接用，低优先）。
3. 频道页/角色页全自动化的最终按键组合已固化，但若换 MOD 组合改变频道列表，需验证自动选道（当前 bridge 自动登录 + `Return` 兜底）。
4. 生产化选择：是否把 7 字节补丁正式化为方案一部分（需作者知情；补丁不动认证、不动存档、只放宽 headless 身份预检）。
