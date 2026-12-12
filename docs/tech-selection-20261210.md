# 90JP（1.7.6 去壳版）Linux / Steam Deck 技术选型报告

> **历史记录（2026-12-10）**：本文是无头路线时期的选型报告，其中"服务端栈不依赖 WinUI/.NET、
> 纯 Wine 可跑"等基础结论至今仍有效；当前方案已切换为官方网页登录版，见 [web-launcher-20261212.md](web-launcher-20261212.md)。
> 文中引用的 `.analysis/` 工作区已清理，不在本仓库内。

日期：2026-12-10 · 分析对象：`1.7.6-服务端.zip`（2026-12-10 构建）+ `DNF_JP_90_Full-2026-12-3完整客户端.zip`
证据工作区：`.analysis/176/`（解包）、`.analysis/smoke-176/`（Wine 冒烟，全部为副本，原始文件未动）
配套：`.analysis/176/REVERSE-176-STATE.md`（静态逆向）、`.analysis/smoke-176/SMOKE-REPORT.md`（运行验证）、`tools/wine_dpapi_decrypt.py`

---

## 摘要（TL;DR）

去壳属实：1.7.6 全部厂商组件（控制程序、登录服、游戏服、GUI、桥接、starter、MOD DLL）为普通编译产物，
`.themida` 段全部消失。在此前提下，实测证明：

1. **整个服务端栈不需要 WinUI，也不需要 .NET**：三个 Go 服务 + HTTP 控制面 + 内嵌 SQLite 已直接在
   Wine 11.21 上跑通（控制程序 READY、SQLite 读写、HTTPS API 监听）。
2. **厂商自带官方无头模式**：`arad-control.exe -native=false`（`--help` 实证）；GUI 只是这套
   HTTP API 的一个桌面客户端（`/api/v1/actions/start-server|start-game|...` 明文出现在 GUI 二进制中）。
3. **WinUI GUI 在 stock Wine 下依然当场死亡**（`NtCreateWaitCompletionPacket` 未实现，1.7.6 换
   NativeAOT 没有改变这一点）——走"修 Wine 跑原 GUI"的旧路线依然是深坑。
4. ~~唯一未解的关卡是控制程序的**桌面会话握手**~~ → **G0 已破解（2026-12-11）**：desktopauth = 静态 Bearer(角色token) + `X-ARAD-Desktop-Role` 头，保活 = GET `/api/v1/ui/presence` SSE 长连接；已用 curl 在 Wine headless 起全服务（详 lifecycle §8）。原表述：DPAPI 凭据已完整离线解密出证书+四个
   角色 token，但 HTTP 头/签名格式未定形；候选 env `ARAD_LOCAL_CONTROL_KEY/ARAD_SECURE_CAPABILITY`
   已定位，一日工作量）。

**推荐路线：以 Linux 原生守护脚本（无图形界面）+ Wine 托管 Windows 二进制 的混合方案**——
Wine 只负责跑 4 个 exe（control/login/game/ARAD.exe），编排、日志、生命周期全在 Linux 侧。
最大残余风险不在启动器，而是 **ARAD.exe 客户端本体从未在 Wine 下实测过**（PoC 必须优先验证）。

---

## 一、现状分析

### 1.1 组件清单与技术栈

| 组件 | 路径（1.7.6 包内） | 技术栈 | 加密/壳 | 关键证据 |
|---|---|---|---|---|
| 后台控制程序（真正的控制面） | `启动器/arad-control.exe` | Go 1.26.11 + cgo SQLite（stripped，buildinfo 完整：`arad-server/gmtools/cmd/launcher`） | 无 | `go version -m`；无 `.themida` |
| 登录服 | `启动器/server/login/arad-login.exe` | Go 1.26.11 | 无（1.7.5 版有 `.themida`，本版脱掉） | 段表 + buildinfo |
| 游戏服 | `启动器/server/opcodes/arad-game.exe` | Go 1.26.11 | 无（同上） | 段表 + buildinfo |
| 启动器 GUI | `启动器/desktop/ARADServer.exe` | C# **WinUI 3 + NativeAOT**（`DotNetRuntimeDebugHeader`、`CSWINRT_*`，纯原生 x64，不再需要 .NET 运行时；解包版 WindowsAppRuntime 全量随行） | 无（1.7.5 为 CoreCLR 单文件包） | rabin2 段表/字符串 |
| 客户端注入桥接 | `启动器/server/patchs/arad_client_bridge/build/*.dll` | 32 位原生 C，导出干净（`AradClientBridgeInstall/…XigncodeV1` 等） | 无（旧版有 `.themida`） | `file`、`rabin2 -E` |
| 客户端 starter | `.../arad_client_starter/build/arad_client_starter.exe` | 32 位原生，挂起方式创建 ARAD.exe 并注入桥接（windows-ab-01 在 Windows 实测过） | 无 | 同上 |
| MOD | `启动器/MOD/*.zip`、`启动器/server/patchs/…Arad*.dll` | 数据包 + ~30 个 32 位 DLL | 无 | manifest |
| 游戏客户端 | `DNF_JP_90_Full/ARAD.exe`（91MB, 32 位） | 日服原版未动：SHA256 `2162bce3…` 与 1.6.1/1.7.5 逐字节一致；自带旧 Themida 残留段但导入表完整（30 DLL/527 imports） | 原始自带残留 | sha256、段表 |
| 依赖库 | avcodec-53/awesomium/fmodex/D3DX9_43/ijl15 等 | 2017 时代常规 DLL；`Script.pvf`(102MB) 在客户端 zip 内 | — | zip 清单 |

manifest 顶层字段实证：`"frontend_protection":"plain", "starter_protection":"plain", "standalone_mode":"release"`。
`使用说明.txt`：单机版，SQLite 内嵌，无 MySQL、无激活/登录/验签，服务端仅绑定 127.0.0.1。

### 1.2 架构与职责

`arad-control.exe` 是唯一控制面（HTTP `/api/v1/*` 共 163 个端点 + SQLite + 进程看护）：
- 启停登录服/游戏服/客户端（Job Object 兜底：GUI 断开 ≈5s 后停服；无 GUI 时 READY 后 30s 无桌面连接
  即 `no-desktop-windows` 自杀，实测于 `control*.log`）。
- MOD 装配（prepared MOD plan，`ARAD_CLIENT_MOD_PLAN_PATH`）、账号/存档、GM 数据、桥接文件安装
  （自动向客户端目录装 EXE/DLL/XEM，含替换 XIGNCODE）。
- GUI（ARADServer.exe）= 这些 API 的桌面客户端：GUI 二进制中明文存在
  `/api/v1/actions/start-server`、`start-game`、`stop-game`、`shutdown`、`/api/v1/session`、
  `/api/v1/ui/presence`、`X-ARAD-Desktop-Role` 等。**结论：GUI 与业务逻辑零耦合，业务逻辑全部在服务端
  进程里，GUI 可整体替换。**
- 桌面会话防护（desktopauth，全部本地、明牌）：控制程序把
  `数据库/state/launcher/native-control.json`（DPAPI 密文）写给 GUI；我们用纯 Python 离线解密成功
  （Wine-DPAPI 算法全参实证，脚本 `tools/wine_dpapi_decrypt.py`）：明文 = 自签 P-256 CA 证书
  （CN=ARAD internal desktop，server+client EKU）+ `control/gm/launcher/server` 四个角色 token。
  直接以 token 试探 Authorization/Cookie/query 头均 403「原生界面会话无效」——差的是请求签名格式，
  不是能力（GUI 还有 `X-ARAD-Builtin-Challenge`/`X-ARAD-Captured-At` 等挑战头线索）。

### 1.3 已实证的 Wine 兼容性（wine-11.21 Staging，全新 prefix）

| 验证项 | 结果 |
|---|---|
| `arad-control.exe --help / -print-security-profile` | ✅ 正常（`auth_required:false`） |
| `arad-control.exe -native=false` 无头启动 | ✅ READY → SQLite 建库（identity `c3508014…`）→ HTTPS 监听 |
| 无桌面 30s 自停 | ✅（唯一副作用，需保持会话或重启兜底） |
| `-state-dir` 传参路径校验在 Wine 下误报（`EvalSymlinks` 经 dosdevices 符号链接） | ⚠️ 用 prefix 内 `C:\` 默认路径规避 |
| `arad-login.exe` / `arad-game.exe` 可执行、CLI 完备 | ✅（login 实跑到要求控制程序签发的 secure capability，佐证必须经由控制程序编排） |
| WinUI GUI（NativeAOT）stock Wine | ❌ `ntdll.dll.NtCreateWaitCompletionPacket` 未实现，与 route-3 冻结结论一致 |
| ARAD.exe 客户端在 Wine | ✅ **已实测（2026-12-11，G2a）**：32 位客户端在 Wine 11.21 Staging 正常加载常驻（RSS ~97MB，WoW64 无 PE/DX 障碍）；无头等待控制端握手时睡在 ntsync 事件上 |
| starter 挂起注入 ARAD.exe | ✅ Windows（windows-ab-01）+ **✅ Wine（G2b）**：挂起创建→`load-external-bridge=ready`→bridge 在客户地址空间内依次过 ~15 个游戏补丁特性（登录界面/大区列表/频道/安全警告 UI/中文文本/防最小化…），最终卡在「本机安全通信」见下 |

作者侧信号：1.7.5 更新日志已出现「修复 DXVK 切换角色时旧纹理提前释放」——作者自己就在针对
Wine/DXVK 环境修 bug，说明客户端在 Wine 生态里并非未开化之地，但仍无直接证据。

### 1.4 关键兼容性障碍（按严重度）

1. ~~**ARAD.exe（32 位 + Themida 残留段）在 Wine 下的实际行为未验证**~~ → **G2 已消险**（2026-12-11）：客户端/starter/bridge 全链路在 Wine 运行（详 lifecycle §7）。残余门 = bridge 安全通信需要活的本地控制端点（launcher 编排依赖，Windows 同此），非 Wine 障碍；下一步与 G0 合流。
2. ~~desktopauth 请求格式未破译~~ → **已破（2026-12-11，G0）**：Bearer+角色头，见 lifecycle §8.1；残余 open item 仅剩 start-client 的存档身份 409 与 body schema（lifecycle §8.4）。
3. WinUI GUI 在 Wine 的绘制门（route-3 已冻结：stock Wine 连 waitpacket 都没有；定制 Wine 走到
   XAML 帧管线后仍无绘制记录）。
4. 无桌面 30s 自停需要「合成桌面会话」或看门狗重启策略。
5. 控制程序路径安全校验对 Wine 前缀布局敏感（须装在 `drive_c` 内，已在冒烟中固化做法）。

---

## 二、方案对比

| # | 方案 | 可行性(实测/推断) | 开发成本 | 维护成本 | 主要风险 | 局限 |
|---|---|---|---|---|---|---|
| 1 | 现有 Wine/Proton 跑原 WinUI GUI | 低——stock 11.21 实测死于 waitpacket；定制 ultimate 版到绘制门即卡死（冻结档案） | 零代码但要养定制 Wine | **高**（每次厂商更新需重建补丁树） | XAML 绘制门无解概率高；Steam Deck 上无法带 Proton 官方兼容层 | 需要 GUI 才存在此路线 |
| 2 | 保留业务逻辑，只换 WinUI 界面层（C# 壳） | 高——GUI 本就是 API 客户端 | 中（重写全部 UI 页面） | 中 | GUI 功能面广（GM/数据管理/AI 配置等），照抄工作量大 | 在 Deck 游戏模式里 GUI 收益小 |
| 3 | **复用控制面 API，做无界面启动器（Linux 原生）** | 高——控制程序/服务端已实测 Wine 可跑；官方 `-native=false` | 小-中（破译握手 + 编排脚本） | 低（跟随厂商 manifest，几乎零维护） | desktopauth 格式若含硬校验（HMAC 串拼接细节）需精读 Go 汇编 | 无图形界面（任务允许）；ARAD.exe 风险另计 |
| 4 | Avalonia 等跨平台框架做替代 GUI | 高（同 3 的 API 依赖） | 中-大 | 中 | 同 3 另加 UI 工作量 | 适合后期给非极客用户；现阶段不必要 |
| 5 | 开源组件重实现控制面功能（连 control 也不要） | 低-中——需复刻 SQLite schema（数百表）、MOD 装配、capability 签发、桥接协议 | 大 | **高**（每次厂商更新追 schema） | 作者声明不让逆向桥接；复刻面越宽越脆 | 除非路线 3 被否，否则无必要 |
| 6 | Linux 原生启动管理器 + Wine 只跑必须组件 | 高——即 3 的部署形态 | 小 | 低 | 依赖 3 的握手结论 | 本身不解决握手/客户端问题，需与 3 组合 |
| 7 | 对原启动器最小修改 | 低——GUI 是 NativeAOT 原生镜像，无 IL 可改；要动的正是厂商声明禁止逆向的段落 | 中 | 高 | 二进制 patch NativeAOT/XAML 栈无先例 | 与"去壳版可自由使用"的精神契合度最低 |

（跨方案公共风险：ARAD.exe 客户端 Wine 实测，任何路线都绕不开，单独列为 PoC 门。）

---

## 三、推荐方案

**首选：方案 3 + 6 组合——「Linux 原生无界面守护 + Wine 托管 Windows 二进制」。**

形态（全部在 Steam Deck 游戏模式可一键）：
```
Steam 非Steam游戏入口 → 启动脚本(Linux原生 bash/python)
   ├─ 1. wine 启动 arad-control.exe -native=false        (Wine)
   ├─ 2. 读 native-control.json → DPAPI 解密 → 桌面会话握手(待破格式)
   ├─ 3. POST /api/v1/actions/start-server   (登录服+游戏服由控制程序拉起)
   ├─ 4. 就绪探测 (17681/7001/77xx + SQLite 心跳)
   ├─ 5. POST /api/v1/actions/start-game → 控制程序经 starter 挂起注入启动 ARAD.exe (Wine)
   ├─ 6. 前台游戏；退出/崩溃 → stop-game / stop-server → 控制程序 30s 自停兜底
   └─ 日志：控制程序自带 launcher.log + 我方脚本日志，路径固定
```
Wine 运行面只有 4 个 Windows 程序（control/login/game/ARAD.exe+注入 DLL），全部已去壳、无 .NET、
无系统服务依赖；编排、保活、日志、存档备份全在 Linux 原生层。DPAPI 解密已有现成纯 Python 实现
（`tools/wine_dpapi_decrypt.py`，含指纹自校验）。

**备选 A（保底可玩）：** 若 desktopauth 短期破不了——用 **Windows VM 一次性准备 + Deck 直启** 的
既暂停路线（deck-split-validation.md）复活：MOD/账号选择/目录绑定在 VM 完成（settings 落盘在
`数据库/`），Deck 侧仍按上表纯 Wine 直启。与首选路线共用 90% 脚本。
**备选 B：** 若首选与备选 A 都撞墙于 ARAD.exe → 回到 route-3 定制 Wine（已冻结资产），代价最高。

**不选：** 1（绘制门无解+维护定制 Wine）、2/4（GUI 工作量大且游戏模式收益低；4 可作为后期增强）、
5（重复造轮子且逆向面广）、7（NativeAOT 无 patch 面）。

选择依据对照任务标准：成功率（服务端全链路实测通过，仅差一个纯协议关卡）＞稳定性（厂商原生二进制原样
复用，不动一字节）＞开发成本（预计首个可玩 PoC 2–5 天）＞维护（跟随原包更新：覆盖 启动器/ 即可）＞
复用（复用度最高）＞更新适应（token 每启动轮换，路径自适应）＞Deck 易用（无 GUI、无多窗口）＞额外依赖
（只要 Wine/Proton，不再需要定制 Wine、mono/gecko）。

---

## 四、最小可行性验证（PoC，全部低成本可逆）

**G0 · desktopauth 破译（预计 ≤1 天，成败即分叉）**
- 控制程序设 `SSLKEYLOGFILE`（Go 支持，Wine 传递 env）+ `tcpdump -i lo`；
  在 rt3-native VM（或任意 Windows 测试机）跑 1.7.6 GUI，抓 GUI→control 全流量并解密；
- 产出物：完整请求序列（握手、presence 心跳、start-server、start-game 的精确头与 body）；
- 止损：若发现是私有二进制帧而非 HTTP/JSON（可能性低），转备选 A。

**G1 · Linux 端脚本化启动服务（预计 ≤1 天，依赖 G0）**
- Python 脚本按 G0 序列：起 control → 解密凭据 → 建立会话（保持心跳抑制 30s 自停）→ start-server；
  验收：`arad-login.exe/arad-game.exe` 进程出现、7001/17681 监听、`ss` + 日志双证。
- 止损：若 capability/Job 机制拒绝非 GUI 父进程 → 备选 A。

**G2 · 客户端进游戏（预计 1–3 天，本 PoC 的真正风险门）**
- 在**新 32 位 capable prefix**（wow64 或 wine32）里按 windows-ab-01 证实的 starter→bridge→ARAD.exe
  链路跑客户端：DXVK 默认；验收分级：进登录画面 → 选角 → 下一个地下城；每级截图存档（对照
  「截图=证据」门规）。
- 若 Themida 残留段发作（VMProtect 式 VM 异常/花屏/闪退），记录首个异常点：ARAD.exe 是日服原版，
  若 Wine 不行则所有路线共死 → 上报并重新立项（例如 Proton 更新、或直接向作者要兼容构建）。

**G3 · 退出与存档安全（预计 ≤1 天）**
- 游戏退出 → stop-game → stop-server → SQLite WAL checkpoint → 校验 `数据库/` 完整性（复制备份对照）；
- 异常注入（kill -9 control / 拔电模拟）→ 重启恢复：锁文件（`controller.lock`、`arad.sqlite3.owner.lock`）清理与自愈。

**不做**：AVX 级性能调优、MOD 花活、GUI——PoC 只验证上述四门。

---

## 五、实施计划

| 阶段 | 目标 | 验收标准 | 停止条件 |
|---|---|---|---|
| P0（已完成） | 1.7.6 去壳确认 + 无头模式发现 | REVERSE-176-STATE.md + SMOKE-REPORT.md | — |
| P1 | G0+G1：Linux 脚本能起/停整套服务端 | 无人值守脚本连续 3 次成功启动至 `游戏会话已停止` 干净回收；存档零改动（sha256 对照） | 3 天未破握手→转备选 A；握手格式确认依赖 GUI 私有帧→转备选 A |
| P2 | G2 客户端 Wine 实测 | G2 分级验收（登录画面为最低线） | ARAD.exe 在最新 Proton 仍无法过登录→冻结全线、携证据找作者（他已在为 DXVK 修 bug） |
| P3 | G3 生命周期 + 存档安全 | 断言全部退出路径无孤儿进程、无 -wal 悬挂；崩溃恢复演练通过 | — |
| P4 | Deck 游戏模式集成 | Steam「非 Steam 程序」一键：进游戏→手柄可用（xinput9_1_0.dll 在，原生 XInput 映射可用）→退出回游戏模式；日志可查（`~/.local/state/90jp/logs`） | 若 Proton 前缀与自管 prefix 冲突 → 固定为自管 wine + steam-run 容器方案 |
| P5 | MOD 流程 | 包内 00–08 MOD zip 经 API 启用/禁用后游戏内生效（至少验证 02 体验优化 + 07 角色拓展） | MOD 装配若强依赖 GUI 事件循环 → 把该项划入备选 A（VM 预配） |
| P6（可选） | 需要图形界面时上 Avalonia 简版（只做开关/日志/进度） | — | — |

每阶段验收都要留下：命令、日志、进程/端口快照、（图形相关）截图——沿用 route-3 的「活窗口+像素证据」门规。

---

## 六、未解决的问题

1. **desktopauth 请求格式**（唯一关键未知）：token 已到手，缺签名/序列细节；证据指向
   `X-ARAD-Builtin-Challenge`、`X-ARAD-Captured-At`、`secure.Challenge` 类型与
   `ARAD_LOCAL_CONTROL_KEY/ARAD_SECURE_CAPABILITY/ARAD_GM_TOKEN_FILE` env；G0 一次抓包即可定形，
   当前所有信心都以此为前提。
2. **ARAD.exe 在 Wine 的真实表现**：从未实测；其 Themida 残留段（无名 83.6MB 主段）历史上只被证实在
   Windows 正常。作者修 DXVK bug 是间接利好，不是证明。
3. `-start-server` 无头直启为何仍要 GUI 会话（实测事件流「等待选择客户端目录」后不动）：G0 抓包会顺带回答。
4. MOD prepared plan 是否 100% 由 control 侧完成（有 `ARAD_CLIENT_MOD_PLAN_PATH` env 线索，未见 GUI 依赖证据）。
5. GUI 断连 5s 停服与无桌面 30s 自停是否可用 presence 心跳完全抑制（机制上像 SSE keepalive，见
   `handlePresence` 中 `Cache-Control: keepalive`）。
6. 版本更新面：`native-control.json` 的 `version:2` 与 role token 每次启动轮换（已实测轮换）；
   若未来厂商改 DPAPI 熵/格式，`wine_dpapi_decrypt.py` 的指纹自校验会立刻报警而不是静默出错。
7. 存档安全边界：旧 MySQL 存档不自动迁移（使用说明明示）；迁移工具与校验在 P3 里补。
8. 法务/作者意愿：桥接 DLL 带「AI 不许逆向」声明——本方案只**使用**其原生接口与公开配置（未反汇编桥接），
   desktopauth 破译落在「兼容性所需的本地文件合法分析」范围内；如作者有明确边界，建议开工前打个招呼。

---

## 附：本次新增证据索引

- 无头启动/自停日志：`.analysis/smoke-176/control*.log`、`ss.log`（start-server 尝试）
- 登录服独立运行日志：`.analysis/smoke-176/login{,2,3,4}.log`（→ secure capability 需求）
- GUI stock Wine 失败：`.analysis/smoke-176/gui.log`
- 凭据解密脚本：`tools/wine_dpapi_decrypt.py`（自校验；离线，不接触原文件）
- 静态逆向：`.analysis/176/REVERSE-176-STATE.md`
- 冻结资产对照：`.proton-probe/AGENTS.md`、`winui-status.md`、`deck-split-validation.md`、`windows-ab-01/REPORT.md`
