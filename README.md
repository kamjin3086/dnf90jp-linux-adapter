# dnf90jp-linux-adapter

在 Linux / Steam Deck 上运行 **Arad90（90JP）单机版**——基于官方网页登录版服务端，**零补丁**：
不改任何程序二进制，用原版 Wine 即可。存档、MOD、GM、试衣间全部走服务端自带的浏览器管理页。

> **原仓库地址**：<https://github.com/kamjin3086/dnf90jp-linux-adapter>
> 本仓库不分发任何游戏二进制。若你从 zip 或分享获得本仓库，请回到上述地址获取更新与反馈。

游玩流程：一键起服务 → 自动弹出浏览器管理页 → 点"启动服务" → 游戏窗口自动弹出 → 进图刷图。

## 准备：上游资源（需自行获取）

本仓库只是"适配层"，运行需要上游 zip（向服务端作者/发行渠道获取）。**当前完整验证的稳定基线是 1.7.8**：

| 资源 | 用途 |
|---|---|
| `1.7.8-服务端.zip`（约 248MB） | 服务端 + 启动器（含全部 MOD；覆盖旧版 启动器/ 即可升级，保留 数据库/） |
| 完整客户端 zip（约 20GB，内含 `DNF_JP_90_Full/`） | 游戏客户端 |
| `1.8.1-服务端.zip`（测试更新包） | 在 1.7.8 环境上替换 `启动器/`；**不含客户端资源**。已验证起服与 MOD 构建，尚未完成选服界面/Deck 验证，步骤见 [版本升级备注](docs/version-upgrades.md) |
| 小魔女客户端资源包（1.8.1 测试更新） | 覆盖到已有客户端根目录；与 1.8.1 服务端包配套，不是完整客户端 |

> **1.8.1 首次升级先走桌面模式管理页。** 新版增加了声明确认、MOD 升级/重新构建等一次性步骤；现有游戏模式脚本仍按 1.7.8 日常启动流程，不自动完成首次迁移。不要只替换文件后直接反复点启动。详细实测范围与未通过项见 [version-upgrades.md](docs/version-upgrades.md)。

## 部署

### 1. 准备 Wine 运行环境（三选一）

**A. 容器镜像（推荐，Deck 免安装）**——Steam Deck 自带 podman：

```bash
# 下载 Release wine-env-11.23 的 tar.zst（约 1.1GB）后：
zstd -d dnf90jp-wine-env-11.23.tar.zst -c | podman load
```

镜像内是 Fedora 官方 wine 11.23 Staging——即本项目全链路验证所用的环境。
后续命令统一加 `ARAD_CONTAINER=podman` 前缀。

**B. Flatpak Wine**：Discover 安装 **Wine**（`org.winehq.Wine`，11.0 stable），命令用
`WINE_CMD="flatpak run --command=wine org.winehq.Wine"`。注意：11.0 stable 有 bridge
注入后 0xC0000005 崩溃的报告，首选容器方案。

**C. 系统 Wine ≥10（Staging 更佳）**：保证 `wine64` 在 PATH 即可。

### 2. 组装环境

```bash
./make-starter.sh "1.7.8-服务端.zip" "完整客户端.zip"
```

容器方式在前面加 `ARAD_CONTAINER=podman`。脚本做三件事：初始化 Wine prefix
（`~/.wine-90jp`）→ 服务端解到 prefix 内 → 客户端解到固定路径。全程只解压，不改任何文件内容。

### 3. 启动

```bash
ARAD_CONTAINER=podman bash tools/web/arad-web.sh up   # 容器方式
bash tools/web/arad-web.sh up                          # 本地 Wine 方式
```

首次约 3 分钟（含 MOD 构建），之后约 1 分钟。浏览器自动弹出管理页
（容器方式下管理页 URL 由脚本从启动日志捕获后打开，也会打印在终端供手动打开），
按页面指引：确认授权文字 → 选客户端目录 → 初始化 MOD → 启动服务 → 游戏窗口自动弹出。

> 从 1.7.8 升级到 1.8.1 测试版时，首次请在桌面模式管理页完成新版声明、MOD 配置升级和运行方案重建（提示“缺少启动哈希”或“单机资源边界已更新”时按页面提示先停止服务再构建），再启动服务/游戏。不要把第三方 MOD ZIP 放进服务端启动器内置 MOD 目录；应放客户端根目录 `MOD/`。本次验证到客户端窗口与登录/频道协议，尚未确认到达选服界面；以 Deck 实测为准。

停止一切：`bash tools/web/arad-web.sh down`（容器方式同样带 `ARAD_CONTAINER=podman`）

## 日常游玩

- **管理页**：`up` 后自动打开；丢了就去终端输出或日志里找 `http://127.0.0.1:<端口>/#<token>`
- **进游戏**：窗口弹出后在选区页敲一下空格/回车进选角页；手柄经 Steam Input 映射键鼠即可
- **建角色**：创建面板需要真实键鼠输入，建议首次部署时在桌面模式建一次，此后日常不再经过
- **存档**：全在 `~/.wine-90jp/drive_c/webver/AradServer/数据库/`，拷走即备份
- **选区页 5 分钟无操作客户端会正常自退**（防挂机），随时从管理页再启动

## MOD

管理页"模组设置"里有 69 个 mod / 9 个包（1.7.8），按依赖自动勾选；1.8.1 的内置集合有调整，以升级后的页面为准。
**改 MOD 组合须先"停止全部"**（构建只能在服务未启动时进行），改完重新"启动服务"。
1.8.1 的第三方 NPK/宽屏 MOD ZIP 放客户端根目录 `MOD/`，不是服务端 `启动器/MOD/`；升级后保存的选择和参数会保留，但需要按页面完成一次重新构建。

可选的 `手柄震动 (Deck)` MOD（`vibration/dist/deck-vibration-0.1.0.zip`，仓库已含预构建文件）用于在 Steam Deck 上通过宿主机马达提供震动：优先直驱内置手柄 hidraw（interface 2 `0xEB` feature report），找不到时回退 evdev `FF_RUMBLE`；需在管理页勾选并由启动脚本启用宿主机守护进程（`DNF_VIBRATION=0` 可禁用）。自动化测试与 Steam Deck 实机验证已通过（2026-12-26）；模组来源/版权说明、安装、验收记录与回退见 [docs/vibration.md](docs/vibration.md)。

## 已知事项

- 窗口固定 802×600，缩放/全屏由 gamescope（Deck）或 WM 处理
- Flatpak 浏览器打不开管理页链接时，手动 `xdg-open` 或检查 portal 权限
- Windows 上行为一致，Windows 用户可直接用官方启动器，无需本仓库

## 仓库内容

```
make-starter.sh            # 从上游两个 zip 组装可运行环境
tools/web/arad-web.sh      # Wine 包装脚本（up / down / status / restart；支持容器模式）
container/                 # wine-env 容器镜像的 Containerfile 与构建说明
docs/                      # 方案说明、Deck 部署、历史存档（索引见 docs/README.md）
evidence/shots/            # 各阶段验证截图
```

## 文档

- [方案说明：架构与验证记录](docs/web-launcher.md)
- [Steam Deck 部署与游戏模式](docs/deck-deployment.md)
- [Steam Deck 启动耗时实测](docs/startup-perf-deck.md)
- [全部文档索引](docs/README.md)
- [版本升级备注](docs/version-upgrades.md)：各版本实测变更、升级步骤与坑（只收录验证过的）
- [Steam Deck 手柄震动](docs/vibration.md)：90JP 采集 DLL（衍生自原作者 MOD，版权归原作者）+ 宿主机 Steam Deck hidraw/evdev 适配、协议/映射、安装验收记录与回退（2026-12-26 实机通过）
- [Steam Deck 键位映射](deck/controller/README.md)：当前在用的 `dnf-steamdeck01.vdf`；需在游戏键位设置中将 `//IOUT` 绑定到数字 `7`（唯一需要搭配的游戏设置）

## 致谢

- **mem** —— Arad90 单机版服务端作者。去壳发布、网页登录版启动器与开放的浏览器管理接口，
  是本项目"零补丁、纯 Wine 即可完整游玩"的前提；没有这些就没有本适配层。
- **各 MOD 制作者** —— 网页登录版内置的 69 个 mod / 9 个功能包（原版修复、体验优化、
  轮回幻境、AI 组队、角色拓展等）出自 MOD 作者们之手，让单机体验得以持续完善。
- **Wine 社区** —— Wine/Staging 与 gamescope 让这套 Windows 服务端栈在 Linux/Steam Deck 上
  原样运行；本仓库未对任何游戏二进制做修改。

代码与文档以 [MIT](LICENSE) 开源。**本项目不含游戏本体**，游戏资源版权归原权利人所有；
MOD 内容版权归各 MOD 作者所有。
