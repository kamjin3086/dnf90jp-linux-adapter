# 90JP 1.7.6 启动器生命周期分析

> **历史记录（2026-12-11）**：针对旧版 WinUI 启动器的行为分析。组件职责边界、SQLite 持久化、
> 状态目录校验等结论对理解服务端仍有参考价值；当前方案为网页登录版，见 [web-launcher-20261212.md](web-launcher-20261212.md)。

任务书：`docs/analyze-task-20261210.md` 后续 · 分析日期 2026-12-11
环境：rt3-native VM（Win10 22H2 19045，alt 用户）；被试 = `C:\Users\alt\EXP\AradServer`
（**干净安装的 1.7.6 完整分发：启动器 GUI + 控制程序 + 服务端 + MOD，从未启动**，数据库目录空）；
客户端目录 = `C:\Users\alt\Desktop\Games\dnf-90jp\DNF_JP_90_Full`（12/10 已注入 bridge）。
观测工具：VM 内 pi + pi-computer-use（驱动 GUI 并回报里程碑）、LC-Agent HTTP（文件/进程/netstat 快照）、
独立 logger（进程/端口/窗口 3s 轮询）、全树快照差分（T0/T1）。证据目录 `.proton-probe/lifecycle/e1/`。

## 0. 组件与职责边界（事实 + 《使用说明.txt》互证）

| 组件 | 形态 | 生命周期角色 |
|---|---|---|
| 启动器 GUI（ARADServer.exe） | C# WinUI3 NativeAOT | 纯前端：目录选择、状态展示、开/关按钮；业务不在它 |
| 控制程序（arad-control.exe） | Go 32/64 native | 核心：SQLite、登录/游戏子服务、bridge 注入检查、安全通道、MOD 状态 |
| 登录服务（arad-login.exe）/ 游戏服务（arad-game.exe） | Go | 控制程序拉起的子进程；固定登录口 7001 |
| 客户端桥（starter 注入） | 32 位 native | 向客户端目录注入 EXE/DLL/XEM，接管登录流程（bridge 日志写进客户端 `aradLog\`） |
| 游戏客户端（ARAD.exe） | 32 位原生 | 被 starter 挂起-注入-放行；日志/异常文件写回客户端目录 |

使用说明明确的设计（本次观测逐条对上）：首次运行创建 `数据库\config.json` + `arad.sqlite3`；
分发时数据库目录必须为空；固定登录端口 7001 不可改；GUI 关闭后约 5s 停游戏会话并退后台服务；
退出时 SQLite release 保留文件。

## 1. E1：干净安装 → 首次启动 → 选服界面 ✔ 完成

### 时间线（VM 时钟，logger 实录 `e1-watch.log`）

| 时刻 | 事件 |
|---|---|
| 05:11:36 | GUI ARADServer.exe 启动（经 启动游戏.lnk） |
| 05:1x | **首次启动弹窗三连**（VM-pi 实操记录 `pi-report-e1launch.txt`）：①“新版本提示·免费共享版本”声明弹窗，**需在输入框键入指定句子“我没有付费购买，我不是傻逼！”后“确认并进入”才解禁**；②MOD 配置升级弹窗→“保留并兼容”；③客户端目录选择对话框→选定 `...\DNF_JP_90_Full`（launcher.log: “客户端目录已更新…核心桥接文件检查完成”） |
| 05:20:50 | 点“启动服务并进入游戏”→ **arad-control 启动**（首启初始化，约 5 分钟：PVF 解析、76MB pvf-startup 缓存、DB 建立） |
| 05:22:45 | **arad-login(→7001) + arad-game 拉起**；多频道 10010/10100/1011x/1012x LISTENING（127.0.0.1） |
| 05:25:51 | 控制程序安全通道口 17681 就绪（GUI 显示“服务器已启动/登录、游戏频道与本机安全通信均已就绪 100%”） |
| 05:25:54 | **arad_client_starter + ARAD.exe 出现**；bridge 在客户端内接管登录 UI（bridge 日志：region_page=1） |
| ~05:26 | 客户端到 **选服/登录页**（“Select your Destiny 请选择进行游戏的大区”，频道列表可见）——观察于 observe_ui（全屏 exclusive，RDP/VNC 截不到客户区，见 §5 已知限制） |
| 05:31:12 | 客户端正常退出（bridge PostQuitMessage→ExitProcess code 0；launcher.log `event=exited ... exit_code=0 elapsed_ms=321814`；secure 网关 EOF）；**服务端栈保持运行**（设计如此：服务由 GUI“关闭”按钮管停） |

### 首启创建的文件（T0→T1 差分 `T0-T1-files.diff`，launcher 侧 +50）

- `数据库\arad.sqlite3(+ -shm/-wal/.owner.lock)`——2.3MB DB + WAL；`backup\` 首备份 + `backup\controller.lock`
- `数据库\config.json`（内容仅 `{"数据库模式":"sqlite","SQLite文件":"arad.sqlite3"}`，明文、GBK 中文键）
- `数据库\mod.json(.lock)`、`mod-config\state-*\plans|selection\*.json`（MOD 计划/选择）
- `数据库\state\launcher\cache\pvf-startup\**`（**76MB PVF 启动缓存**，内容寻址 sha256.bin）、`state\launcher\controller.lock`、`client-features\...`
- `数据库\desktop\standalone-*-ack-control.bin`（声明/MOD 兼容的“已确认”持久化——**弹窗只出现一次**的原因）
- `数据库\AiParty\standalone\server-<sha>\accounts\1\blade-logging.json`（账号 1 的服务器日志）
- `启动器\ARAD\aradLog\{launcher.log,desktop-*.log}` + `启动器\desktop\runtime\logs\desktop\*.log`
- 客户端目录：本-run 仅日志更新（`aradLog\client-1-bridge.log` 等；bridge 的 EXE/DLL/XEM 为 12/10 首注入，本次检查通过未重写→**注入幂等**）；旧的 12/10 异常日志被清理（日志轮换策略）
- 注册表：无新增 HKCU\Software 键；TEMP/AppData 无游戏侧新增（AppData 只有 Edge 噪音）

### 端口事实（全部 127.0.0.1，无 0.0.0.0 暴露）

7001=arad-login；17681=arad-control 安全通道；17683+61448=控制程序(bridge 网关/proxy)；
10010/10100/10111/10112/10120/10121=arad-game 频道。

### 进程形态事实

arad-control WS≈33MB；arad-game 就绪后 827MB（PVF 常驻，对应 host win-boot.sh 9GB 注释）；
arad-login 8MB；GUI 35MB。starter 以 suspend-inject-resume 拉起 ARAD.exe（windows-ab-01 已证）。

## 2. E2：正常退出 → 二次启动 ✔ 完成

基线 = T1（首启后服务运行态）。证据：`e1/e2-relaunch-report.txt`、`T2-T3-T1diff.txt`、logger 实录。

### 正常退出（逐级验证使用说明）

1. GUI“关闭”按钮（自动化名 StopSegment/停止服务）→ footer 变“服务器未启动”；
   **arad-login、arad-game 立即退出；arad-control 与 GUI 存活**（服务停了但控制程序不隨服务停而退）。
2. GUI 原生标题栏 X 按钮：VM-pi 用 UIA Invoke、真实指针点击(867,21)、Alt+F4 三种手段**均无法关闭**该
   WinUI3 窗口（只关掉 tooltip 浮层）——GUI 自动化/Deck 集成需注意，提退出要绕过标题栏。
3. `taskkill`（无 /f，即 WM_CLOSE 优雅退出）→ **12s 内 ARADServer 与 arad-control 全退**（级联停止，
   印证使用说明“关闭 GUI 后约 5s 停后台”）。退出后：全部端口释放、`arad.sqlite3-wal`=0（已 checkpoint）、
   DB 保留 2326528B、`owner.lock` 保留（锁不靠文件存在性）。

### 二次启动（T2 退出态 → T3 运行态）

VM-pi 重跑启动任务，**207s** 到达选服页（首启 968s，因为无首次弹窗、无 DB/缓存冷建）。
二次启动相对首启的**新增极少**（tree-launcher +3）：仅 `backup\...-2`（每次启动一个 DB 备份）、
运行期字体解包（`state\launcher\runtime\fonts\session-*`）、`dll-config-index.json`/`server-processes\*.json` 更新。
PVF 缓存**未重建**（复用）。

客户端日志按**会话序号轮转**：首启的 `client-1*.log` 被 DEL，本次生成 `client-2{,-bridge}.log`/`client-2.pid`
（单活动客户端日志，旧的清理）。异常日志同样带 pid 时间戳新文件名 + 删旧。

退出→二次启动过程中出现“温馨提示/是否退出游戏”残留确认弹窗（按钮 确认退出/保持打开），VM-pi 选“保持打开”。

**对 headless 的含义**：二次启动几乎不新建文件，状态全在 DB + 可复用缓存；外部启动器只需
（control 已运行）→ 起服务 → 起客户端，无需重复首启的弹窗/DB 初始化。
## 3. E3：修改单个配置 → 读回验证 ✔ 完成（2026-12-11）

选定项：功能设置面板→「模组页启动游戏」开关（控制服务启动后是否自动拉起客户端）。

| 步骤 | 结果 |
|---|---|
| 修改 | 关闭→开启，点「保存设置」，InfoBar「模组页游戏操作已开启」 |
| 落盘 | `数据库\desktop\standalone\interface.json` 中 `"mod_page_launch":true`（**明文 JSON**，mtime 同步；launcher 自身 UI 偏好全部在这一层，不在 DB） |
| UI 读回 | 重开功能设置面板，开关仍为开 |
| **重启服务读回** | 停止服务（瞬时）→ 启动服务（~75s）→ 开关仍为开，且**行为效应同步验证**：服务启动后 ~3s 客户端自动拉起（正是该开关的语义） |
| 还原 | 开关→关闭，InfoBar「已关闭」，磁盘确认 `mod_page_launch:false` |

其他发现：
- 配置不存在 `数据库\配置\` 目录（之前推测错误）；实际分布：控制端状态=`state\launcher\native-control.json`（明文，内含 DPAPI 包裹的凭据 blob + 控制端点 URL），游戏侧业务配置=`runtime_configurations` 表，launcher UI 偏好=`desktop\standalone\interface.json`，MOD 配置=`mod.json`+`mod-config\`。
- native-control.json 结构：`{credentials: DPAPI(base64), endpoint: https://127.0.0.1:61448/, server_root, version:2}` —— headless 方案直接可读，GUI↔control 的 IPC 就是一个带自签 TLS 的本地 HTTP 端点。
- 角色选择界面的「終了ゲーム」按钮对非扫描码点击无响应（城镇内菜单点击成功，见 §4）；WM_CLOSE 可在角色选择界面优雅退出进程（不弹提示）。

## 4. E4：游戏内退出与存档持久化 ✔ 完成（2026-12-11）

### 4.1 建角与入城（人工辅助；T4 基线 = t4.zip + t4db.txt）

- 选区 Cain → 建角（女祭司）命名 TEST4E4 → 进银色村庄。DB 基线：`chars=1 items=2 quests=1`，行数据 job=14 / town_id=1 / pos(474,336) / tutorial_state=2，入城后任务进度 1/1 同步入库。
- ⚠ 自动化关键发现：**游戏窗口拒绝 UIA InvokePattern 点击**（bridge 读 UI 正常、act 无效），需 SendInput 扫描码级输入。UIA 只读监控可行，交互驱动必须真输入事件。

### 4.2 游戏内正常退出

Esc → 菜单底行「終了ゲーム」→ 确认「本当に終了しますか？」→確定 → **ARAD.exe 自行退出，服务栈全部存活，不弹 launcher 提示**（温馨提示只在强关窗口时出现，见 §2）。退出后 DB 只读查：角色/物品/任务完好；WAL 保持 4MB 未 checkpoint（游戏服务端持续持有 DB，任意连接经 WAL 均可见全量；关服务时才 checkpoint，见 E2）。

### 4.3 二次进入验证持久（208s）

launcher 复用（服务已启动，「打开游戏」直接可用）→ 选区→频道→角色列表 **1/128，TEST4E4 Lv1 女祭司在列**（`e4-reenter-charselect.png`）——创建/任务/位置数据在退出-重启周期后完整保留。热服务下二次到角色选择约 3.5 分钟。

### 4.4 集成含义

- 存档 = 服务端 SQLite，内容级持久验证通过；两种退出路径（游戏内/关服务）数据均完整。
- Deck headless 可绕过建角/选服 UI（DB 即状态）；若保留这些 UI，驱动层必须用真输入事件（SendInput / Linux 对应 UInput），UIA 仅用于只读监控。

## 5. 观测手段与已知限制

- 全屏 exclusive 游戏画面**不经** QEMU VNC/RDP 显示通道；VM-pi observe_ui 可读（UIA/图像）或
  后续用 guest 端 CopyFromScreen 抓客户区回传（E2 起加上）。
- vncdotool 键入对 guest 无效；一切输入走 RDP(xdotool)/monitor keys.py。
- LC-Agent/PIWork 双通道（powershell 命令 / pi 任务），见 `.proton-probe/lifecycle/VM-PI.md`。
- 客户端目录当前非全新（bridge 已注入）。若要“bridge 首注入”的完整差分，用附件盘全新副本
  （需给 exFAT 分区盘符，guest 里 automount 只给了 E: 但卷未见内容——遗留项）。

## 6. 对 Linux/Wine 路线的直接含义（更新 tech-selection）

1. GUI 是薄壳：E1 的**全部实质工作**（DB、服务、bridge 检查、PVF 缓存、端口）由 arad-control 完成，
   headless 路线只需复刻“GUI→control”的少量调用（启动服务/启动游戏/状态查询），与本任务开头结论一致。
2. 首启成本大头 = PVF 解析 + 76MB 缓存 + 800MB 服务端常驻——与 GUI 无关，Wine 侧 headless 也要预留。
3. “首次弹窗三连”中**声明确认是硬门槛**（要打字确认），外部启动器要么预置
   `standalone-release-ack-control.bin` 等 ack 文件，要么按桌面auth接口发等价确认——不可绕过语义。
4. 生命周期脚本要点（Steam Deck 一键流）：冷启 control(headless) → 建会话 → 起服务 → 等 7001/17681 →
   starter 拉客户端；退出 = 客户端关 → （服务可继续或显式停）→ GUI 关时 5s 会话回收 → SQLite release 保留文件。
5. 声明/确认、MOD 选择等一次性状态都是**文件**（ack .bin / mod-config json），可移植、可预置——无隐藏注册表依赖。

## 7. G2：ARAD.exe 客户端裸 Wine 验证 ✔ 完成（2026-12-11）

主报告点名的“最大残余风险”。独立 Wine 前缀（wine-11.21 Staging，全新，Xvfb :79 软渲染）实测，
客户端目录 = `DNF_JP_90_原版`（脚本 `Script.pvf` md5 `eeb8e166…` 与 VM E4 基线逐字节一致，
`ARAD.exe` sha256 `2162bce3…` 与 VM 一致）。

### 7.1 G2a — 裸 ARAD.exe（无参数）
- 进程加载并常驻（RSS ~97MB），睡在 `ntsync` 事件等待——即**等待 launcher 握手**，无 PE/位数/段表/加载错误。
- RADV/Mesa EGL 初始化出现（渲染栈可达）；无窗口创建（正常：未注入、无会话票据）。
- 结论：**32 位客户端 + Themida 残留段在 Wine 无加载障碍**。

### 7.2 G2b — starter 挂起注入 + bridge（bridge 已就位链）
命令链（对齐 §18.1 官方链，bridge/pvf/MOD DLL 从 VM 拉回，MOD 计划 `当前方案` 一并搬入）：
```
arad_client_starter.exe --exe ARAD.exe --bridge arad_client_bridge.dll
  -- aradLog/client-N.pid -- 9?127.0.0.1?7001?arad?<64hex>?0...
env: ARAD_RUNTIME_MOD_CACHE_DIR / ARAD_CLIENT_MOD_PLAN_PATH / ARAD_CLIENT_DLLS / ARAD_REPAIR_PRICE_PERCENT …
```
- **注入成功**：`create-suspended-client-ready` → `load-external-bridge state=… result=ready`。
- bridge 在客户地址空间内初始化，**依次通过 ~15 个特性**（登录界面状态/流程、大区列表、频道、
  安全警告界面 patch、外置中文文本、防最小化、EXTERNAL_GUARD `target=nmco-network-stack` 挂钩…）。
- 唯一拦截门 = **「本机安全通信」→ `SECURE_NETWORK_STOP stage=configuration reason=tcp-routes-missing`**，
  随后 starter `terminate-failed-client`（win32=1114 DLL_INIT_FAILED）。
- 迭代定位：多数 `ARAD_*` 配置门可逐个喂环境变量通过（REPAIR_PRICE…）；安全通信门的
  `tcp-routes` 是 bridge 到**本地 HTTPS 控制端点**（`native-control.json` 的 `127.0.0.1:<随机>` +
  `ARAD_LOCAL_CONTROL_KEY` / ARAD-LOCAL-HANDSHAKE-V3）的握手配置——独立裸客户端**没有活的 arad-control**，
  故路由缺失。**Windows 侧同样需要活的 control 服务**（对照 E1：安全通道 17681 / 控制端点先于客户端）。

### 7.3 判定与下一步
- ✅ 消险：客户端本体、starter、注入式 bridge **全部在 Wine 正常运行**，无 Wine 特有硬障碍。
- ⚠️ 残余门是**架构编排依赖**（bridge 安全通信需 control 端点），与 Wine 无关；
  headless 方案里 control 本就先行（Go，已证 `-native` 可 Wine/可 Linux 原生）。
- → 与 G0（desktopauth/控制端点握手映射）合流：G2-full = 同一 prefix 内起 `arad-control -native=true` +
  login + game，由 control 用正确 env/票据拉起客户端，验证 bridge 过安全通信门并进登录界面。
- 证据目录：`.proton-probe/g2/`（client 副本、patchs、mod-cache、pfx、多份 starter/bridge 日志）。

## 8. G0：desktopauth 握手破解 + Linux/Wine 全 headless 服务启动 ✔ 完成（2026-12-11）

### 8.1 认证契约（离线破解，无需抓包）
控制程序 HTTPS 端点的「原生界面会话」实际为**静态 Bearer token + 角色头**，非摘要认证、非 mTLS：

```
Authorization: Bearer <16字节token的URL-safe base64>
X-ARAD-Desktop-Role: launcher|gm|...
```

- token 来源：`数据库/state/launcher/native-control.json` 的 `credentials`（Wine-DPAPI 密文，
  `tools/wine_dpapi_decrypt.py` 离线解密）= `certificate`（CN=ARAD internal desktop 公钥证书，仅发布用）
  + **4 个 16 字节 token：`control`/`launcher`/`gm`/`server`**（进程内共享密钥）。
- 403 文案「原生界面会话无效或此入口无权访问」同时覆盖认证失败与角色权限不足；
  GET `/api/v1/session` 用 launcher token 即 200（capabilities/launch_policy/settings 全量状态）。
- 角色分布（实测）：launcher = session/health/client-directory/preflight/actions/*；
  gm = mods/unified/rescan|build、settings/general、gm/data/accounts；presence = launcher。
- TLS 私钥不落盘（Go 内嵌证书栈，Windows 证书库未存），但服务器不要求客户端证书——
  **curl 即可完整驱动**。

### 8.2 保活 = presence SSE 长连接
control 无 GUI 时 30s `reason=no-desktop-windows` 自杀。破解：GUI 的「桌面窗口附着」语义
就是长连接 `GET /api/v1/ui/presence`（`event: attached`，control 侧日志
`[desktop] window=attached count=1`）。curl 长挂此连接即可无限期保活（control 每 ~30s 重连一次即可）。
POST presence 恒 403（勿用）。

### 8.3 Linux/Wine headless 完整启动链（已在 host Wine 11.21 验证）
前置布局（相对 VM 布局 1:1 镜像，root=C:\dnf）：
- `C:\dnf\启动器\{arad-control.exe, desktop\, manifest.json, MOD\*.zip(1.7.6 随包), server\}`
- `server\{login\arad-login.exe, opcodes\arad-game.exe, patchs\{bridge,starter,runtime,pvf_native}\build\}`
  —— `启动器\server\patchs\*\build\` 必须齐（PUT client-directory 校验 bridge/starter PE）
- `C:\MOD\*.zip`（rescan 的 builtin_root，缺则 MOD 覆盖校验永远不过）
- `数据库\` 与 `启动器\` 同级（目录角色校验）
- launcher.json `free_mode` 不能替代 MOD 方案构建（true 仍要求构建），保持 false 走正规链。

命令行（与 VM 实况一致）：
```
wine64 arad-control.exe -native=false -root C:\dnf\启动器\server -state-dir C:\dnf\数据库\state\launcher
```
（不带 -root 时默认 `..`，会把打包服务找成 `C:\dnf\server\...` 而报「未找到打包的登录服务」。）

API 序列（全部 curl 实证）：
1. presence 保活挂起（launcher token）
2. `PUT /api/v1/client-directory {"path":"C:\\...客户端目录"}` → 200 + settings
3. `POST /api/v1/mods/unified/rescan` (gm) → 200 revision
4. `POST /api/v1/mods/unified/preflight {}` (launcher) → needs_prepare/target_revision
5. `POST /api/v1/mods/unified/build {}` (gm) → 200；`/api/v1/mods/progress` 轮询到
   `err NONE / 98 保存方案 / done`（**Script.mod.pvf 合并构建在 Linux Wine 全量跑通**）
6. `POST /api/v1/actions/start-server` → `login 127.0.0.1:7001 running pid=… + game 127.0.0.1:10010` ✔
7. `POST /api/v1/actions/start-client {}`（须带 Content-Type: application/json）
   → 409「单机存档身份已变化」——**open item**（见 8.4）

### 8.4 残余与 open items
- **start-client 409**：control 记录的存档身份（installation/存档指纹）与当前会话不一致；
  `gm/data/accounts` 能列出账号（id=1 arad）。需要找到「重新绑定当前存档账号」调用
  （候选：actions 前对 account 的一次 select/refresh；start-client body 的真实 schema 未明）。
  属 control 内部状态机，**与 Wine / 认证均无关**。
- presence 的正确 POST body 未明（GET 已足够保活）。
- GUI NativeAOT 在 Wine 仍死（NtCreateWaitCompletionPacket），但 headless 后不再需要 GUI。
- 证据：`.proton-probe/g2/g0*.sh`、`/tmp/g0r2.out`、`g0ctrl.log`；解密工具 `tools/wine_dpapi_decrypt.py`。

### 8.5 判定
**主路线（Linux 原生 headless 守护 + Wine 托管 Windows 组件）的认证与编排关口全部打通**：
桌面 GUI 的全部有效职责（授权、保活、客户端目录、MOD 方案、服务启停）都可被
curl 级 HTTP 调用替代；无 GUI 依赖、无秘密外拷（token 由本机 DPAPI 可离线解出）。
