# 90JP (DNF 90jp 单机版) Linux / Wine 运行方案

在 Linux（含 Steam Deck）上用 **普通 Wine + 无头守护脚本** 运行 90JP 单机版（1.7.6 解包版）
的技术验证与实现仓库：完整的技术选型、生命周期逆向分析、可运行的启动脚本与运行证据。

**当前状态：链路已跑通。** 一条命令完成 `控制程序 → MOD 选择/构建 → 登录服/游戏服 → 原厂客户端 → 角色选择页（可交互）`；
MOD 就绪后冷启动到全服务运行 **35 秒**，整体内存约 3.3 GB。详见
[deck-integration](docs/deck-integration-20261211.md) 与 [G1 运行日志](docs/evidence/G1-RUNLOG.md)。

## 方案概要

| 组件 | 形态 | 说明 |
|---|---|---|
| 控制面 | 原厂 `arad-control.exe -native=false`（Go，跑在 Wine 里） | 通过其自带 HTTP API 驱动（Bearer token + `X-ARAD-Desktop-Role`） |
| 启动器 | `tools/headless/arad.sh`（bash，Linux 原生） | 替代 WinUI GUI（NativeAOT 在 Wine 下不可用），幂等 up/down/status |
| 服务端 | 原厂 `arad-login.exe` / `arad-game.exe`（Wine） | :7001 / :10010，仅回环 |
| 客户端 | 原厂 `ARAD.exe`（32 位，Wine WoW64）+ starter/bridge 注入链 | 正常登录票据，未绕认证 |
| MOD | 原厂扫描/预检/构建 API | 产出 `Script.mod.pvf`，构建需停服 |

认证、存档身份、MOD 校验全部走原厂机制；唯一代码改动是对**测试副本** `arad-control.exe`
的 7 字节补丁（放宽无头模式下 GUI 桌面握手才可填充的身份预检空值，不动认证与存档），
原文件保持原样，细节见 G1-RUNLOG §4。

## 目录结构

```
docs/                     正式报告
  tech-selection-20261210.md      技术选型（为什么是 Wine+无头控制面）
  launcher-lifecycle-analysis.md  原厂启动器生命周期 E1–E4 全量分析（VM Windows 实测）
  deck-integration-20261211.md    Steam Deck 集成方案与验收数据
  tasks/                          阶段任务书（历史输入）
  evidence/                       逆向/实现证据（G1 日志、冒烟报告、状态档案）
tools/
  headless/arad.sh        ★ 无头启动器（up/down/status/restart）
  wine_dpapi_decrypt.py   native-control.json DPAPI 解密（取 4 个角色 token）
  probes/                 G0/G1 阶段 API 探针脚本（接口考古存档，非生产件）
evidence/shots/           实测截图（选区/频道/角色选择、VM 路线城镇画面）
experiments/              VM 对照实验（Windows GUI 生命周期观测工具与说明）
```

## 快速开始（Linux 主机）

依赖：`wine`（≥ 11 Staging，含 WoW64）、`Xvfb`、`xdotool`、`curl`、`python3`。

1. 准备资产（见下节），建立 Wine prefix 并放入：
   - `C:\dnf\启动器`（1.7.6 服务端包 + MOD 目录）
   - `C:\dnf\数据库`（control 状态与 SQLite 存档；首启自动生成）
   - 客户端目录（完整客户端解包）
2. 对 prefix 内 `arad-control.exe` 测试副本打 7 字节补丁（偏移与字节见 G1-RUNLOG §4）。
3. 编辑 `tools/headless/arad.sh` 配置头（prefix 路径、客户端 Windows 路径、显示号），
   把 `tools/wine_dpapi_decrypt.py` 放到对应位置。
4. `arad.sh up`（首次含 MOD build，6–8 分钟；之后 35 秒级）。
5. Steam Deck 游戏模式接法见 [deck-integration](docs/deck-integration-20261211.md) §3。

## 大文件资产准备（不在本仓库内）

游戏本体与作者发布包未随仓库分发（体积与版权原因），需自行取得。全部应为
**作者发布的 1.7.6 解包版**（本仓库结论仅对该版本验证有效）：

| 资产 | 体积（实测） | 放置位置（prefix 内 Windows 路径） | 说明 |
|---|---|---|---|
| `1.7.6-服务端.zip` | 239 MB | 解出 `AradServer\启动器` → `C:\dnf\启动器` | 含启动器全套、`server/` patchs、内置 MOD 9 个 zip（`启动器\MOD\00-…08-*.zip`） |
| 完整客户端（例：`完整客户端-2026-12-03 弓箭手添加`） | ~19 GB | 任意目录，`arad.sh` 的 `ARAD_CLIENT_DIR` 指向它 | 含 `ARAD.exe`、starter/bridge `patchs\`、`aradLog\` |
| `背景视频-用于启动器图库添加.zip` | 108 MB | `启动器\arad-native-resources\`（可选） | 仅 GUI 启动器图库用，无头路线可不要 |
| `MOD制作教程.zip` / `Arad90单机版本使用攻略.pdf` | 0.2 / 31 MB | 参考文档 | 作者原始文档 |

要点：
- MOD 的 9 个内置 zip 已在服务端包内（`启动器\MOD\`），control 的 `mods/unified/rescan` 直接识别；
  首次 `build` 必须在**所有游戏服务停止**时进行，产出的 `Script.mod.pvf` 是 start-server 的硬前提。
- 全新建库后需把 `mod.json` 的 `database_identity` 同步为新库的 `arad_sqlite_identity.database_id`
  （`arad.sh` 现有 prefix 已一致；重建库时注意）。
- 存档即 `C:\dnf\数据库\` 整目录（SQLite WAL），`arad.sh down` 已做 checkpoint，rsync 即完整备份。
- 版权提示：客户端/服务端资源属原游戏权利方，解包版由作者分发与授权；本仓库只包含
  自研脚本、分析与截图证据，不含任何游戏二进制。

## 已知限制

- GUI 原生启动器（WinUI 3 NativeAOT）在 Wine 下不可用 → 无头脚本替代（选型报告 §弃用原因）。
- 0 角色账号在客户端"创建角色"面板对 XTEST 合成点击不响应；首次建角建议桌面模式键鼠
  或 scancode 级注入完成一次（VM Windows 路线已验证建角/进城镇/存档持久化闭环）。
- 实验环境为 wine-11.21 Staging；Proton 理论可用但验证背书是 Wine Staging。
