# 1.7.6 三组件逆向现状报告（2026-12 去壳版）

分析对象：`1.7.6-服务端.zip`（12-10 构建）+ `完整客户端-2026-12-03/DNF_JP_90_Full-2026-12-3完整客户端.zip`。
解包工作区：`.analysis/176/`。对照物：`.proton-probe/AradServer/`（1.6.1/1.7.5 期包）、`.proton-probe/winui-status.md`、`windows-ab-01/REPORT.md`、`windows-175-01`。

## 一句话结论

**去壳属实且彻底**：1.7.6 包内所有厂商自制组件（控制程序、登录服、游戏服、启动器 GUI、桥接、MOD DLL、starter）全部是普通编译产物，`.themida` 段全部消失；而且启动器 GUI 在 1.7.6 从 **.NET 10 CoreCLR 单文件包**换成了 **C# WinUI 3 NativeAOT**（纯原生镜像，不再需要 coreclr）。ARAD.exe 客户端本体从未被作者改动（三个版本 SHA 完全一致），它自带的 Themida 残留段与 1.7.6 无关。

## 逐项证据

### 1. 启动器 GUI — `启动器/desktop/ARADServer.exe`（18,999,296 B，FileVersion 1.7.6.0）

| 项 | 1.7.5 包（1.6.1.0 版本资源） | 1.7.6 |
|---|---|---|
| 运行时 | .NET 10 CoreCLR 10.0.15，framework-dependent **单文件 bundle**（内嵌 `ARADServer.dll` + `System.Private.CoreLib`，可用 ilspycmd 从容器反编译） | **NativeAOT**（.NET 10，coreclr 版本串 10.0.1526.53008）：导出 `DotNetRuntimeDebugHeader`、aka.ms/nativeaot-compat 错误串、`CSWINRT_*` 投影开关、无任何 CLR/COM 目录、无 bundle 容器 magic |
| 依赖 | 需要机器装 .NET 10 Desktop 运行时 | 零 CLR 依赖，纯原生 |
| WinUI | unpackaged WinUI 3，`desktop/` 带全套解包版 WindowsAppRuntime | 相同 |

关键点：
- 厂商 XAML 栈 **逐字节未变**：`Microsoft.ui.xaml.dll`(0554f662…)、`CoreMessagingXP.dll`(78e2b33c…)、`Microsoft.WindowsAppRuntime.dll`(81e23b02…)、`Microsoft.UI.Xaml.Controls.dll`(00f947b4…) 与 1.7.5 完全同哈希 → **wine-uwp/wine-ultimate 两条路线卡住的绘制门（XAML 帧管线等待 Wine 不发出的 DMIT/CoreMessaging 抬升事件）不会因为这次升级自动消失**。
- 但 wine-ultimate 路线上属于 **CoreCLR 本身**的那部分故障（JIT/ILInterpreter/GC/线程池在 Wine 上的问题、以及单文件 bundle 解包）随 NativeAOT 全部消失。
- 副作用：NativeAOT 没有 IL，**老办法「从 bundle 抽 DLL 用 ilspycmd 反编译启动器」失效**，登录器逻辑（含 desktopauth 握手）要改从 Go 控制端或原生代码去挖。
- `native-control.json` 在 exe 同目录，配合 `启动游戏.lnk`；zip 清单里未见 Windows 安装器/MSIX。

### 2. 后台控制 — `启动器/arad-control.exe`（35,838,464 B）

- `go version -m` 直接读出：`go1.26.11`，`arad-server/gmtools/cmd/launcher`，build tags `arad_standalone,arad_windows_share,arad_standalone_distribution`，`CGO_ENABLED=1` + `mattn/go-sqlite3 v1.14.52`（内嵌 SQLite，与使用说明一致）。本地模块树：`channel / clientembed / game / licensing / login / opcodes`。
- HTTP 控制面 `/api/v1/*` 端点全部明文可读（mods、dlls、client-directory、database、dialogue、ai-profiles、champion-config……远超旧记录估计的 89 个）。
- 防盗链路仍在但全部明牌：字符串可见 `desktopauth / DesktopHandler / DesktopClient / NATIVE-CONTROL / native_control.go / desktop-stop / CryptProtectData (DPAPI) / bcryptprimitives.dll`。GUI 断连 → Job Object 兜底杀服务（「关窗约 5 秒停服」）。单机版无激活/验签（使用说明已删去 1.7.5 那句「登录服、游戏服、启动组件与桥接沿用保护」，改为「单机程序、桥接和自建 MOD DLL 使用普通编译产物」）。
- 注意：1.7.5 时代它本来就没壳（Go stripped，155 imports）；变化是 1.7.6 带全量 Go buildinfo，模块/依赖/构建参数全部公开。

### 3. 登录服 / 游戏服 — `server/login/arad-login.exe`（13.9 MB）、`server/opcodes/arad-game.exe`（44.9 MB）

- 1.7.6：同为 go1.26.11，buildinfo 完整（`arad-server/login`、`arad-server/opcodes/game/cmd/server`），**无 `.themida` 段**。
- 1.7.5 对照：`go version -m` 读不出（"unknown"），段表里带 **`.themida`**（外加重复 .edata/.idata）→ **旧版这两个确实是 Themida 壳，新版彻底脱掉了**。这是「作者主动去加密」最直接的落点。
- x86-64 Go 运行时 + cgo SQLite，Wine 可跑性理论上无障碍（未实测）。

### 4. 客户端注入组件（全部新去壳）

- `arad_client_bridge.dll` 及 ~30 个 `Arad*.dll` MOD：PE32 (i386)，段 `.text/.rdata/.data/.fptable/.reloc`，导入 bcrypt/GDI 等常规 API；导出表干净齐全：`AradClientBridgeInstall / Status / Uninstall、AradEmbeddedBridgeStart、AradExternalBridgeStart、AradBridgeXigncodeV1、AradNativeEntryOwnerContractV1…`。旧版同名 DLL 带 `.themida` 段，新版没有。
- `arad_client_starter.exe`（176 KB，PE32）：普通 6 段原生 exe，职责不变——以挂起方式创建 `ARAD.exe` 并注入桥接（windows-ab-01 已证实）。
- bridge 里带一段「ARAD-authored module…AI 不许逆向」的声明字符串，无实际防护作用。

### 5. 客户端 — `DNF_JP_90_Full/ARAD.exe`（91,197,440 B，v5.2.1.13）

- **SHA256 = 2162bce3…，与 1.6.1 原版、1.7.5 Client175、2026-12-03 完整客户端逐字节相同** → 作者从没动过 ARAD.exe，「去加密」不涉及它。
- 段表：无名 83.6 MB rwx 主段（熵 5.80）、`.paim`、`nxywxgyn`、`cegrhbdo`、`.abmeta`、`.rsrcdpi`、重复 `.idata`/`.import`；`"Themida"` 字符串位于 0x517b4b1（无名第二段起点附近）。入口 0x2efce45 是普通 MSVC 风格代码，导入表完整（30 DLL / 527 imports，含 wininet、wintrust、netapi32）。判断：这是**原始日服 ARAD.exe 自带的 Themida 残留段**（当年打包残留/低烈度形态），在 Windows 上多年可正常游戏。
- 它在 Wine 下的行为**从未被验证过**——此前两条路线都停在启动器，没走到客户端阶段。这是新方案里最大的未知数（次要依赖 awesomium/fmodex/D3D9_43/ijl15 等均为 2017 时代常规 DLL，Wine 兼容性历来良好）。
- ⚠️ 需要跟 VM 校对：1.7.6 包内 update_log 只到 `2026-12-06-standalone-1.7.5.md`，其中已写明「**修复 DXVK 切换角色时旧纹理被提前释放的问题**」——作者已经明确针对 Wine/DXVK 环境做修复，说明配套 ARAD.exe 可能有比本 zip（ARAD.exe 日期 10-23）更新的 1.7.6 版本。核对 VM 里 `Desktop/Games/dnf-90jp` 的 ARAD.exe SHA 即可确认。

## 对「新办法」的地基判断

1. **服务端侧 Wine 阻碍基本清零**：三个 Go 服务 + starter + 全部注入 DLL 已无壳、无 .NET、无额外系统 DLL 依赖；以前卡登录服的 Themida 不复存在。
2. **控制面完整公开**：arad-control = 真正控制平面（HTTP `/api/v1/*` + SQLite + MOD 装配 + Job Object 看护），GUI 只是壳。desktopauth/DPAPI 握手要在非 WinUI 前端方案里复刻的话，现在直接对着 stripped Go 二进制做（buildinfo+字符串全在），比之前拆 CoreCLR/NativeAOT 容易一个量级。
3. **WinUI GUI 的硬骨头不变**：厂商 XAML/CoreMessaging DLL 没变，绘制门还在；但 .NET 运行时变量已从方程里消掉（NativeAOT）。
4. **客户端是空白页**：ARAD.exe 在 Wine 下的实际表现（含 Themida 残留段、GDI/D3D9/fmod/avcodec/awesomium）没有任何实测数据。

## 建议的最小验证序列（下一步再展开）

1. 取 VM 内 1.7.6 实际三件套的 SHA，与本报告对照。
2. Wine 冒烟：`arad-control.exe`（看 desktopauth/HTTP 起没起）→ `arad-login.exe` / `arad-game.exe`。
3. Wine 冒烟：starter 挂起创建 ARAD.exe + 注入 bridge，能否进登录/选角画面。
