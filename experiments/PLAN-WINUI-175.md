# 90JP 1.7.5：让原版 WinUI 启动器在 Wine / Proton 上运行

**主计划与证据索引 · 2026-12-08 修订 · 状态：P0 已验收；P1-A 等上游候选，P1-B 未解冻；Wine G1 未通过**

## 状态简记

- **2026-12-08 · P0 完成：** [执行单与证据](.proton-probe/ultimate-01/p0/RUNBOOK.md)。原生同探针复验 16,000 绿像素和 `Clicks: 0 → 1`；顶层 67 个厂商文件在解包、host probe 与 VM FAT 一致。检查器能拒绝 `Loaded` 但 0 绿像素、回调成功但未重绘等反例。
- **2026-12-08 · P1-A 卡点：** 重新查询 canonical `ultimate-sync`，仍为 `60d9ce8`，没有符合筛选条件的已知修复。未新建 Wine 构建或跑 Gallery。
- **2026-12-08 · P1-B 卡点：** 只读复查既有输出证据。缺少能隔离「消费者执行」与「送到可见目标」的独立候选；原生后续包也非矩形特有。未启动旧实验。
- **2026-12-08 16:03 +08:00 · P1 扩展筛选结束：** `ultimate-sync` 相对 `a771c7b` 仅有 5 个内置 XAML 文件变化；另外核对了上游 `ultimate` 旧分支（`f2613f31`，表 7 的第 1 项也是通用占位）和 `main`（`78407fc7`，无 `dlls/` 构建树）。未找到可复验候选。详见 [P1 筛选记录](.proton-probe/ultimate-01/p0/P1-SCREENING.md)。两线都不重编；等相关上游变更或独立输出桥候选，不重复跑同一失败组合。

## 目标与范围

目标是在 Linux 上通过 Wine 或 Proton 运行 **1.7.5 原包的 `启动游戏.lnk` 所指向的 `启动器/desktop/ARADServer.exe`**，看到真实界面、完成交互，并让启动器按官方流程管理服务和客户端。最终在 Steam Deck 游戏模式复验；不要求同时支持每个 Wine/Proton 版本。先过 Linux 启动器门，再投入 32 位客户端和 Deck 集成。

**暂停 Windows 构建 MOD + Proton 无 UI 跑游戏的拆分路线。** 1.7.5 官方实测：关闭最后一个启动器窗口后，`ARADServer.exe`、`arad-control.exe`、`arad-login.exe`、`arad-game.exe` 全部退出；包内未发现厂商支持的独立冷启动入口。不写无 UI/Deck 启动脚本、不绕启动器。Windows 隔离 VM 仅作成功行为的对照，不计为 Wine/Deck 通过。

- **2026-12-08 · 本地修复轮 01 已启动：** 不再把找到上游候选当作本地诊断的前置条件。用独立 `60d9ce8` 干净工作树建立 x64 基线，固定同一 1.7.5 探针；构建完成后自动跑 shape。见 [修复轮状态](.proton-probe/ultimate-01/repair-01/STATUS.md)。本轮最多 2 工程日，只修有独立回归点的缺口；`wine-uwp` 仍冻结。

- **2026-12-08 · 修复轮 01 干净基线已复现：** x64 构建退出 0；两次新 prefix 各四帧 0 绿。针对性追踪确认第一个失败是内置 CoreMessaging 拒绝 `IExportMessageSession` 的 IID，早于 `Shape.Loaded`；还没有修改 Wine。证据见 [修复轮状态](.proton-probe/ultimate-01/repair-01/STATUS.md)。

- **2026-12-08 · 会话/端口独立回归测试已建立：** Windows 系统正例通过；Wine 内置拒绝 IID；随包 XP 在 Wine 上身份正确但不能创建端口；Windows 系统 DLL 在 Wine 上因 `CoreMessagingRegistrar` 不存在而先 fail-fast。两条现成复用路径均未放行；未改 Wine，详见 [修复轮证据](.proton-probe/ultimate-01/repair-01/STATUS.md#会话与端口独立测试)。

- **2026-12-08 · Windows 取证提速：** [离线命令通道](.proton-probe/windows-175-01/guest-bridge/README.md)已实测传文件、执行、回传 stdout/stderr/退出码及超时处理。原生注册器探针一键跑完约 2.1 秒：未发布与撤销后查询都是 `0x87b20809`，发布后查到不同的非零端点句柄。G1 仍未通过；接下来用这个通道核对端点行为，不再逐键输入和截图抄日志。

- **2026-12-08 · 原生端点生命周期已复验两次：** 范围值 2 下，普通查找每次分配独立句柄；撤销只影响名称，关闭源才使已有查找句柄的端口查询失效。另一进程的同名普通查询不可见。旧 Wine 的直接返回句柄与原生契约不符，不移植；[原始证据与下一边界](.proton-probe/ultimate-01/repair-01/STATUS.md#注册器原生端点生命周期范围值-2)。

- **2026-12-08 · 原生 shape 调用路径收窄：** 两次带追踪的原生对照仍有 16,000 绿像素。系统 DLL 捕获 `CreatePort → CreateEndpoint → PublishEndpoint`；另一路 XP 会话在发布前已有收发，并在绘制前被 `dwmcorei` 用于建立会话宿主。不能把两条路径混做一个补丁；[证据与限制](.proton-probe/ultimate-01/repair-01/STATUS.md#原生-shape系统诊断发布与-xp-会话分开观察)。

- **2026-12-08 · 首个本地兼容修复已验证：** `NtAlpcCreatePort` 对 `OBJ_OPENIF` 的三个结果修前与 Windows 不符；修后两个新 prefix 的八项默认 DACL 状态/句柄对照全部一致。诊断测试使用的 Owner Rights 显式 DACL 仍返回拒绝；补丁版 shape 仍卡在原 CoreMessaging IID。见 [补丁和原始证据](.proton-probe/ultimate-01/repair-01/STATUS.md#本地修复alpc-创建标志与原生对齐)。

## 当前结论（截至 2026-12-08）

| 路线 | 已证实 | 尚缺 / 决策 |
|---|---|---|
| Windows 1.7.5 对照 | 同一 shape 探针绘出精确 16,000 个 `#32CD32` 像素。官方流程用同一角色进城三次；候选 MOD 关 → 开 → 反选重建后关闭，菜单显示两行「频道／选择」→ 一行「选择频道」→ 恢复两行。三次均有 PVF 重定向；命中不等于候选开启。 | 对照可用于 Linux 验收；不是 Linux 或无 UI 成功。 |
| **A · wine-ultimate / `ultimate-sync`（优先）** | `a771c7b` x64 构建成功、Win32 对照正常。在本地实验补丁和 `Windows.Globalization=n` 下，两轮均有 `Shape.Loaded`，一轮随后 ISM `E_NOINTERFACE`，另一轮存活到采集结束；八帧都是 0 绿像素。 | 没有绘制或输入通过证据。FUDK 查系统输入表 7，表项仍是占位；日志还有系统 DLL 加载失败。`60d9ce8` 仅改内置 XAML 的集合和事件处理，不是已知相关候选。当前补丁树保留作证据，不继续叠补丁。 |
| **B · `wine-uwp`（备用）** | 历史实验观察到 `SetRoot` 和首批输出到达消费者，但仍是 0 paint ops / 0 绿像素。原生出现的 68 字节后续批次，在空窗和 shape 都有；既不能当作矩形内容，也不是已证实的修复点。 | 旧工作树和 prefix 保持冻结；只复用对照方法和证据。新实验须有可独立验证的输出桥假设、干净构建，并按项目约束取得明确解冻批准。 |

两条 Wine 路线都没通过共同绘制门；不同包、不同追踪与渲染配置下的启动深度不能拿来排名。A 优先是因为有公开正例可复验、系统 ABI 边界可核对，不是因为已证明更接近交付。

## 排期与止损

以下是 **建议排期（2026-12-09 至 12-18）**，不是已安排的后台任务。投入上限为实际工程时间；编译等待另计。后续阶段只在门禁通过后开始，不能因为到了日期就跳过。

| 时间 / 上限 | 阶段 | 交付物与停止条件 |
|---|---|---|
| **12-09～12-10 / 1 工程日** | **P0：统一验收基线**。锁定 1.7.5 原包 DLL 和探针哈希、Win 原生对照、Linux 渲染后端与日志等级；验证 `shape` 的像素与事件检查、`plain` 的点击前后状态采集。 | 一张可复现执行单，含命令、预期输出、失败样例及证据目录。先验证检测器，不能把 `Loaded`、窗口句柄或追踪下“不崩”当成成功。 |
| **12-11～12-14 / 最多 2 工程日** | **P1-A：筛选 `ultimate-sync` 候选**。从 `a771c7b` 审查相关上游差异，优先找明确覆盖 app-local WinAppSDK 输入/合成或可复现同级场景的修改。仅对符合条件的一版干净构建先跑上游 Gallery 正例，再做同包 1.7.5 验证。 | 记提交、适用理由与通过/失败证据。仅有 Clock/Calculator 修复、仅 Gallery 通过、或需要靠未知函数表/假成功维持启动，均不放行。找不到相关候选就结束该轮，不为重跑而重跑。 |
| **12-15～12-16 / 最多 1 工程日** | **P1-B：复核 `wine-uwp` 输出证据**。仅在 A 未通过时考虑。先用已有覆盖日志收敛到一个可以 A/B 证伪的边界，例如提交进入消费者后是否产生可归因的 paint ops；不要把重放原生包当实验。 | 有独立候选 + 可证伪预期 + 明确解冻批准，才在新目录里测一次；否则只登记证据缺口，继续冻结。 |
| **12-17～12-18 / 半日复盘** | **路线决策**。通过 G1 的路线进 P2；都未过则两条都暂停，列清可重启的外部条件。 | 更新本页状态，记录首个未通过的门、命令和路径。禁止把无 UI 拆分重新当默认回退。 |
| **G1 通过后 / 预计 1～2 工程日** | **P2：原版 WinUI 启动器（G2）**。保持通过 G1 的构建和配置，测试原包启动、主要页面、MOD 构建、退出重开。 | 客户端/服务若失败，先区分 UI 与运行时；不改原包二进制。 |
| **G2 通过后 / 预计 2～3 工程日** | **P3：官方全链路与 Deck（G3/G4）**。确认 x86 客户端支持，先 Linux 再 Steam Deck 游戏模式。 | 单独记录 WoW64 构建、原版游戏 A 和候选 MOD 开/关。若失败，明确卡在构建、服务、客户端还是 Deck 集成，不回退到 headless。 |

## 阶段门：达到什么才继续

1. **G1 — 同包最小探针。** 用 1.7.5 随包 DLL；两个新 prefix 均捕获 160×100 纯绿色矩形（精确 16,000 像素）和 `Shape.Loaded`；`plain` 的 `Clicks: 0` 点击变为 `Clicks: 1` 并抓到重绘。Windows 同探针为正对照。Gallery 只证明该候选配置可用，不能代替 G1。
2. **G2 — 官方启动器。** 通过同一构建打开原包 `ARADServer.exe`，看到真实文字和控件；主页、MOD 页实际点击并切换；用官方「构建运行方案」得到可核验产物；正常退出并重开再现。启动器为 x64；G2 不等于支持 x86 游戏。
3. **G3 — Linux 官方运行闭环。** 按官方入口起服务与 x86 `ARAD.exe`，先让候选关闭的 A 登录进城、正常退出并再冷启；再按 A → B → A′ 复验 MOD，保持必选支持框架不变。三态保留产物哈希、各自桥接日志及菜单截图。不把桥日志的重定向次数当开关证据。最终关闭启动器确认受管服务正常停止。
4. **G4 — Deck 游戏模式。** 用明确构建/版本和独立 prefix，在 Windows VM 不参与运行时完成 G3 等价验收；只在正式入口和所需参数已证实后做 Steam 集成。Linux 通过、Deck 未测要分别标注。

## 每轮执行规则与索引

- 两条路线独立构建、独立 prefix，不混补丁、系统 DLL 或 DXVK；不重用 1.6.1 产物。保留原包和基准 VM 盘不变，Windows 用离线 overlay。任何诊断覆盖只作 A/B，注明配置，不作为发布修复。
- 每轮只变一个变量，先写预期、再记录实际。收集提交、原包/探针哈希、构建/命令、渲染后端、日志、截图和退出状态；存活、`S_OK` 占位和追踪差异均不算通过。失败只能关闭当前假设；缺证据则暂停，不猜 IID、不拼私有协议。
- **A 路线：** [wine-ultimate 诊断与上游筛选](.proton-probe/ultimate-01/RESULT.md) · [shape runner](.proton-probe/ultimate-01/run-shape.sh) · [轻量追踪证据](.proton-probe/ultimate-01/shape-reviewlight/result.txt) · [模块追踪证据](.proton-probe/ultimate-01/shape-review/result.txt)。
- **B 路线：** [wine-uwp 最后检查点](.proton-probe/route3-28d6ad3d-partner.md) · [版本审计](.proton-probe/route3-version-audit.md) · [冻结边界](.proton-probe/AGENTS.md)。
- **共同对照：** [最小探针源码](.proton-probe/winui-minimal-smoke.c) · [Windows 探针契约](.proton-probe/uwp/route3-native/NATIVE-ORACLE.md) · [1.7.5 原生 shape 截图](.proton-probe/ultimate-01/native-oracle/natshape1.png) · [1.7.5 原版行为与 MOD 报告](.proton-probe/windows-175-01/REPORT.md) · [暂停的拆分方案](.proton-probe/deck-split-validation.md)。

**本轮结果与接续：** [修复记录](.proton-probe/ultimate-01/repair-01/STATUS.md) 记录了发布监听对象继承源端口 DACL 的拒绝→通过回归，以及已由 Windows 运行时槽位和独立合同测试验证的 slot 13（无端口 `CreateEndpoint`）。同包 Wine shape 已从 slot 13 快速失败前进到真实本地端点入表，但两次均未进入 `ApplicationInitializationCallback.Invoke`，仍然 0 绿像素。首个未通过的门仍是 **G1 绘制与交互**。

**新增 A/B：** 后续复核确认所谓等待其实是 FrameworkUdk 在 `+0xda0f` 释放被误写的端口对象时异常。Wine 宣告 UniversalApiContract 16，却实现了 Windows 10 的 CoreMessaging 布局；原生 19045 的合同扫描结果是 10。仅在隔离实验里挂载 cap=10 的 `wintypes.dll` 后，已在两个新 prefix 越过回调并完成 `Application.CreateInstance`，有详细日志和低日志复验。默认构建未降级；此试验不代表可把全局 contract 改为 10。接续时先定位 `Window` 激活结果缺失的实际完成边界，并在投入更多合成工作前解决正确的契约/ABI 配对，不继续猜槽、不解冻旧输出桥或混用 XP/DWM 会话。

**窗口激活差分已定位：** Windows 原生的 DWM 工作线程成功注册提交完成事件后发就绪信号，Wine 在同一路径失败后进入清理；关闭本地同步快路径也不改变结果。独立红/绿探针已把故障收敛到 `DCompPrivates_SetCommitCompletionEvent`：同包 Windows 返回 `S_OK`，Wine 把 `6b556968…` slot 8 的对象指针当成 HRESULT。已按原生实测修正 slot 8：每设备持有一个提交事件，重复注册拒绝；`NULL` 不是撤销，注册时不发事件，仅显式提交完成才发。独立合同和真实窗口均通过；两个干净 Wine prefix（含低日志）已到 `Shape.Loaded`。首帧隔离也已完成：同包原生参考显示窗口 `visible=1 cloaked=0`、形状 visual 在 `Loaded` 后接上树（`160x100`+父级+子级）且 `Rendering` 连续；Wine 已映射可见顶层窗口并到 `Shape.Loaded`，但形状 visual 永远停在 `0x0`/无父级/无子级，`Rendering` 只到第 2 次，没有任何一帧被呈现。因此断在内容生产（visual/target 装配与 XAML 合成节拍），不在呈现侧；门禁 `check-first-frame.py` 已把这条分叉固定下来。下一轮先取 `Rendering` 第 2 次之后 XAML UI 线程进入等待的入口栈，判定它在等合成输入通道还是 XAML 自身节拍，再动手；cap=10 仍仅限隔离诊断。

← [工作空间入口](WORKSPACE.md)

## 2026-12-09 增量

- wineserver 退出期无界递归已修（`event-sync-transition-only.patch`，门禁 `ultimate-01/repair-01/check-teardown-crash.py`）；第二次 `CompositionTarget.Rendering` 之后的阻塞已缩小到厂商 XAML 帧管线等待 Wine 不发出的事件（`Lifted DMIT`/CoreMessaging 抬升接收候选），继续推进需解冻 CoreMessagingXP。
