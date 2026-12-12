# 90JP-DNF · Steam Deck 单机版

在 Linux / Steam Deck 上运行 Arad90 九十五单机版——**网页登录版服务端，零补丁**：不改任何程序二进制，用原版 Wine 即可，存档、MOD、GM、试衣间全部走服务端自带的浏览器管理页。

完整游玩流程：一键起服务 → 自动弹出浏览器管理页 → 点"启动服务" → 游戏窗口自动弹出 → 进图刷图。全程无命令行。

## 部署（三步）

### 1. 装 Wine（Steam Deck）

桌面模式下打开 Discover，安装 **Wine (Staging)**。
已装其他 Wine 的桌面系统，保证有 `wine64` 命令即可。

### 2. 准备服务端和客户端

**服务端**：下载下方 [Releases](../../releases) 中的 `v1.7.6-web-starter`，解压到任意位置，例如：

```
~/arad/AradServer/
```

**客户端**：把完整客户端解压到 Wine 前缀内，**最终路径必须是**：

```
~/.wine-90jp/drive_c/users/
  user/Desktop/Games/dnf-90jp/DNF_JP_90_Full
```

该目录下应有 `ARAD.exe` 和 `Tenparty/`。注意是平铺（不要套一层文件夹），
路径差一层，启动器都会报"找不到客户端"。

### 3. 启动

```bash
ARAD_PREFIX=~/.wine-90jp WINE_CMD="flatpak run --command=wine net.zerody.WineStaging" \
  bash tools/web/arad-web.sh up
```

首次约 3 分钟（含 MOD 构建），之后约 1 分钟。浏览器弹出管理页 → 点**启动服务** → 游戏窗口自动弹出。

停止一切：

```bash
ARAD_PREFIX=~/.wine-90jp bash tools/web/arad-web.sh down
```

## 日常游玩

- **管理页**：每次 `up` 后浏览器自动打开，或手动访问服务地址（地址在终端输出里，形如 `http://127.0.0.1:随机端口/#token`）
- **选角色进游戏**：窗口弹出后在"选择服务器"页敲一下空格/回车即进选角页；窗口是焦点时手柄映射即可操作
- **换人/退出**：游戏内退出后服务自动回选服页，可直接换号；关窗口不影响服务
- **选服页 5 分钟无操作会正常关闭**（防挂机保护），再 `up` 一次即可
- **存档**：角色、进度、MOD 配置都在服务端目录的"数据库"里，整个 `AradServer/` 目录就是全部——拷走即备份

## MOD

管理页里有"模组设置"，共 69 个 mod / 9 个可选包，按依赖关系自动勾选。
初始只开"模组支持"核心和"原版修复·少女房入口"两项。

> 注意：**MOD 构建必须在服务未启动时进行**（页面上有提示）。想换 mod 组合，先"停止全部"，改选后重新"启动服务"。

## 已知事项

- 窗口分辨率固定 802×600，全屏或缩放请自行为 Wine 设置
- 首次进图前在选服页敲一次空格/回车；键盘映射到 Steam Input 最稳
- Deck 建议用 Flatpak 版 Wine Staging，并给脚本里的 `flatpak run` 前缀（见上）
- 本机 Windows 环境（Win10/Win11 裸机或虚拟机）行为一致，Windows 用户可直接用官方 Windows 启动器

## 仓库内容

```
tools/web/arad-web.sh          # 当前方案唯一脚本（up / down / status）
tools/legacy/                   # 已退役的无头编排脚本（回滚用，tag pre-webver）
tools/patch_identity_check.py  # 旧版方案的二进制补丁（仅回滚用）
tools/probes/                   # 早期逆向探针脚本
docs/                           # 文档，索引见 docs/README.md
experiments/                     # WinUI/VM 时代实验记录（仅存档）
evidence/shots/                  # 各阶段验证截图
```

## 技术背景（可选阅读）

- [网页登录版启动器：架构与验证记录](docs/web-launcher-20261212.md) ← 当前方案完整说明
- [技术选型报告](docs/tech-selection-20261210.md) · [生命周期分析](docs/launcher-lifecycle-analysis.md)
- [Deck 游戏模式集成](docs/deck-integration-20261211.md)
- [全部文档索引](docs/README.md)
- 旧版（非网页登录版）的无头无 GUI 方案与 7 字节补丁原理见 `tools/legacy/` 与 `pre-webver` 标签

## Releases

| 版本 | 内容 | 说明 |
|---|---|---|
| **v1.7.6-web-starter** | 网页登录版服务端 + 已初始化的数据库 + Windows 系统组件包 | **推荐**，解压即用 |
| v1.7.6-starter | 旧版无头 starter（含二进制补丁） | 已退役，仅存档 |

## 许可与致谢

本项目不含游戏本体，所有游戏资源版权归原权利人所有；本仓库仅包含自制的脚本、文档与验证记录。
感谢 Arad90 单机版服务端作者提供网页登录版与开放的管理接口，使 Linux 侧无需任何补丁即可完整游玩。
