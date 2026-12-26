# DNF 90JP(ARAD90) 启动器（Deck 用）

一个脚本 `deck/dnf-start.sh`，两种模式。**先看这张表就知道该用哪个：**

| 你想干什么 | 用什么入口 | 会发生什么 |
|---|---|---|
| **改 MOD、首次配置、看日志、排错** | **桌面模式**：双击桌面图标「DNF 90JP(ARAD90) 管理页」 | 起服务端 → 打开**管理页**（浏览器）。页面上可以：确认授权、选客户端目录、勾选/构建 MOD、启动服务、启动游戏、看运行日志 |
| **玩游戏（推荐）** | **游戏模式**：Steam 里点「DNF 90JP(ARAD90)」 | 起服务端 → **自动**启动服务 + 客户端（不开浏览器）→ 十几秒～2 分钟直接进游戏；退出游戏后自动清理全部进程 |

一句话：**桌面模式 = 配置台（构建 MOD），游戏模式 = 直接玩。** 两边只是同一个服务端的不同入口，存档、MOD、角色完全共用。

---

## 1. 首次使用（只在桌面模式做一次）

> **从 1.7.8 升级到 1.8.1 测试版：先不要直接用游戏模式一键启动。** 新版第一次启动有新版免费分享声明确认，并按页面提示完成 MOD 配置升级和运行方案重建（保留旧选择；提示“缺少启动哈希”或“单机资源边界已更新”时先停止服务再构建）。当前游戏模式脚本未针对 1.8.1 首次迁移改写，只在桌面模式管理页完成这些一次性步骤后，才回到日常一键启动。第三方 NPK/宽屏 MOD ZIP 放客户端根目录 `MOD/`，不是服务端内置 `启动器/MOD/`。已验证范围与限制见 [版本升级备注](../docs/version-upgrades.md)。
>
> 若使用可选的 `手柄震动 (Deck)` MOD（`vibration/dist/deck-vibration-0.1.0.zip`，已随仓库提供），1.8.1 首次仍需**用户本人**在桌面模式管理页完成声明确认、MOD 重扫并勾选 `手柄震动 (Deck)`、按提示重建运行方案；步骤、来源/版权说明与实机验收记录（2026-12-26 通过）见 [docs/vibration.md](../docs/vibration.md)。

```sh
# 1) 安装桌面快捷方式（生成 ~/Desktop/DNF90JP-管理页.desktop）
bash ~/Projects/dnf90jp-linux-adapter/deck/install-desktop-shortcut.sh

# 2) 双击桌面「DNF 90JP(ARAD90) 管理页」
#    页面上按顺序做：
#    ① 逐字输入授权文字
#    ② 客户端目录选 C:\Users\<用户名>\Desktop\Games\dnf-90jp\DNF_JP_90_Full
#    ③ 「模组设置」里勾选 MOD → 初始化/构建
#    ④ 「启动服务」→「启动游戏」，确认能进游戏
#    ⑤ 用键鼠建一个角色（创建面板不吃合成点击，必须真实键鼠）
```

> 只有"授权"和"选客户端目录"这两步是**必须**在页面里做的。做完之后，游戏模式就能一键进游戏了。

## 2. 日常游玩（游戏模式，推荐）

Steam 桌面模式 → 左下角「添加游戏」→「添加非 Steam 游戏」→ 浏览，选：

```
/home/deck/Projects/dnf90jp-linux-adapter/deck/dnf-start.sh
```

名字改成 `DNF 90JP(ARAD90)`，**启动参数留空**（脚本内部已经处理好容器、wine、SNMP 修复等环境变量）。

之后：切游戏模式 → 点它 → 等十几秒～2 分钟（首次冷启会久一点，Steam 会转圈，属于正常）→ 游戏窗口出现。
退出：游戏里正常退出，或 Steam 里「退出游戏」→ 脚本会把服务端、容器、wine 进程全部收掉。

## Steam Deck 键位映射

当前使用的 Steam Deck 键位映射与导入说明见 [controller/README.md](controller/README.md)（`controller/dnf-steamdeck01.vdf`）。唯一需要搭配的游戏内设置：在游戏键位设置中将 `//IOUT` 绑定到数字 `7`（移动物品快捷指令），其余游戏键位不用动。

## 3. 两边分别能做什么

| | 桌面模式（管理页） | 游戏模式（默认模式） |
|---|---|---|
| 确认授权文字 | ✅ | — |
| 选/换客户端目录 | ✅ | — |
| 勾选 MOD、构建 MOD | ✅ | ❌（不要在游戏模式改 MOD） |
| 启动服务 / 停止服务 | ✅（页面上手动点） | ✅（脚本自动） |
| 启动游戏 | ✅（页面上点） | ✅（脚本自动） |
| 看运行日志 | ✅（页面「日志」） | ❌（看 `/tmp/dnf-start.log`） |
| 玩游戏 | ✅ 可以（窗口模式） | ✅ 推荐（gamescope 全屏） |
| 退出后自动清理 | ❌（要自己在页面点「停止全部」或退出） | ✅ |

## 4. 改 MOD 的标准流程（别跳步）

MOD **只能在服务没启动时**构建，所以顺序是：

1. 游戏模式下退出游戏（整脚本会收尾；或在管理页点「停止全部」）
2. 桌面模式双击「管理页」→「模组设置」→ 改勾选 → 「构建」
3. 页面「停止全部」→ 关掉浏览器
4. 切游戏模式，点「DNF 90JP(ARAD90)」开玩

## 5. 启动速度与内存：两个可选策略

服务端加载是 CPU 密集型：容器从 `podman run` 到管理页 200 约 2 秒，其余时间用于把客户端 PVF 资源目录
解析进内存索引（`arad-game.exe` 最终常驻约 2.2 GB），加载期约占 5.5 个核。

实测对照（同一版服务端 1.7.6，数据来自上游基准文档 `docs/startup-perf-20261212.md` 与本地）：

| 平台 | 服务端加载 | 说明 |
|---|---|---|
| x86 主机（Ryzen AI MAX+ 395，32T，Wine 11.21 Staging，**默认 2 MOD**） | **28~30 s**（其中单线程「地下城目录」12.3 s 占 40%） | 冷/热差仅 8% → CPU 瓶颈 |
| Steam Deck（容器 wine 11.23 Staging，默认 2 MOD） | **112~118 s**（MOD 重建后首次更长） | 主机 32 线程 / Deck 8 线程，加载期约 5.5 核 |

> 两侧 MOD 选择一致（默认 2 个模块）。改完 MOD 后的第一次启动会额外建立"衣柜预览资源"索引，耗时更长。

| 策略 | 下次启动耗时 | 资源代价 | 怎么开 |
|---|---|---|---|
| **每次退出即全停**（默认） | 热态 ~60 s / MOD 重建后首次 ~105 s（有进度条，不是假死） | 0 | 默认 |
| **保留服务端**（常玩时推荐） | **~5 秒**（只起客户端） | 常驻 **2.6 GB 内存** + 约 0.2 个核；端口仅本机 `7001/10010/17681`，不占 GPU，不影响其他游戏 | Steam 快捷方式「属性 → 启动选项」填 `DNF_KEEP_SERVER=1 %command%` |

保留模式下：游戏退出后服务端继续跑，`DNF_IDLE_MIN`（默认 30）分钟无活动自动停；
想立刻停：`bash deck/dnf-start.sh --stop`，或在管理页点「停止全部」。

## 6. 排错

| 现象 | 看哪里 / 怎么办 |
|---|---|
| 一直转圈不出游戏 | `/tmp/dnf-start.log` 里每 15~30 秒有状态行（容器/端口/窗口/客户端 pid），看它卡在哪一步 |
| 游戏没声音 | 容器需要把宿主 PipeWire/Pulse 的 socket 与 `/dev/snd` 透进去（`tools/web/arad-web.sh` 已处理）。自查：`podman exec arad-web-srv sh -c 'echo $PULSE_SERVER; ls /dev/snd | wc -l'`，以及宿主 `pactl list sink-inputs` 里应能看到 `application.name = "ARAD"` |
| 页面能开但提示「无法连接 ARAD」 | 说明服务端已不在（多半被另一个启动器实例的收尾动作关掉了）。脚本已按容器 ID 判定归属，只停自己启动的那个；遇到时重新从快捷方式启动即可 |
| 管理页打不开 | `~/DNF90JP-管理页.txt` 里是当前这次运行的完整 URL（每次启动端口和 token 都会变） |
| 客户端启动即崩（0xC0000005） | 就是 wine 的 SNMP 取 MAC 问题，脚本已强制 `inetmib1=d;snmpapi=d`；如果日志里 `容器内 WINEDLLOVERRIDES=` 没这两项，说明被外部环境覆盖了 |
| 页面/接口报等待类提示，但服务端仍在加载 | 就绪以 `ss` 看到 `7001+10010` 或 `launch-progress done=true` 为准；脚本按此判据等待，期间不重启服务端 |
| 上次异常退出留下残留 | 脚本每次启动会先 `podman rm -f arad-web-srv`；手动兜底：`bash tools/web/arad-web.sh down` |
| 手柄不震动 / 卡持续震动 | 先看 `/tmp/dnf-vibration.log`；卡震动立刻 `bash deck/dnf-start.sh --stop`（或 `kill "$(cat /tmp/dnf-vibration.pid)"`，勿先 `kill -9`）。无设备/无事件/配置排查与回退见 [docs/vibration.md](../docs/vibration.md) |
| 想清空重来 | 删 `~/.wine-90jp/drive_c/webver/AradServer/数据库/` 会丢存档，**先备份** |

日志文件：

- `/tmp/dnf-start.log` —— 启动器自己的日志（每轮自动把上一轮存成 `.prev`，方便对比桌面/游戏模式）
- `/tmp/arad-web.log` —— ARADServer（wine）自身输出
- `/tmp/dnf-start.log.chrome` —— 浏览器输出
- `/tmp/dnf-vibration.log` —— 震动守护进程日志（若启用；DLL 日志在客户端 `aradLog/DfoVibrationDeck.log`）

## 7. 脚本参数与环境变量

```sh
deck/dnf-start.sh            # 默认 = auto：起服务 + 客户端，直接进游戏（游戏模式用）
deck/dnf-start.sh --web      # web 模式：只起服务端并打开管理页（桌面模式用）
```

| 变量 | 默认 | 说明 |
|---|---|---|
| `ARAD_CONTAINER` | `podman` | 留空则用本机 `wine64` |
| `ARAD_PREFIX` | `~/.wine-90jp` | Wine prefix |
| `WINE_CMD` | `wine64` | 非容器模式下的 wine 命令 |
| `DNF_KEEP_SERVER` | `0` | `1`=游戏退出后保留服务端（下次秒进，占 ~2.6 GB 内存） |
| `DNF_IDLE_MIN` | `30` | 保留模式下空闲多少分钟自动停 |
| `DNF_TRACE` | 空 | 设 `1` 打印 shell trace |
| `DNF_FAST_START_RETRY` | `1` | 默认开启「快速重试」启发式；设 `0` 禁用。精确条件与 Fedora/Deck A/B 实测见 [fast-start-178.md](../docs/fast-start-178.md) |
| `DNF_VIBRATION` | `1` | 默认随启动脚本自动启停宿主机震动守护进程（`vibration/daemon.py`）；设 `0` 禁用。日志 `/tmp/dnf-vibration.log`，构建/安装/验收/回退见 [docs/vibration.md](../docs/vibration.md) |

### 快速重试：`DNF_FAST_START_RETRY`（默认开，设 `0` 禁用）

默认开启；仅字面 `0` 禁用（不设或设 `1` 均为开启）。脚本不把这个变量写入任何文件；若曾把 `DNF_FAST_START_RETRY=0` 加进 Steam 启动选项，移除即可恢复默认。开启后也**不是每轮都提前**：仅当首次启动请求由 curl 成功返回 503、且响应是完整合法的 `error.code=service_transition` JSON 时授予一次性资格，并在等待的第 5、10 秒两次只读检查都确认「未转场（running/done 均为布尔 false）且 7001/10010 未在任何本地地址监听」时，才允许提前一次进入下一轮请求；任一次不满足即取消资格、按常规等待。就绪判据（双端口 / done=true）与重试上限不变。这是启发式优化，**仅在首次 503 且服务端确实空闲时**才有收益；Deck 桌面模式 A/B 实测窗口出现约省 52~59 秒（见 docs/fast-start-178.md）。

启动等待期间（进度条/服务端加载中）**不要在管理页重复点「启动服务」、也不要重跑启动脚本**：脚本对 503/转场的既定策略是继续等待、不重启服务端，重复手动起服会与加载过程竞态。

日志在 `/tmp/dnf-start.log`（每轮启动与 `--stop` 都会把上一轮轮转为 `.prev`，只留最近一轮），可能含会话 token；外发前只摘「时间戳＋固定事件词」，禁止整行粘贴或外发 `~/DNF90JP-管理页.txt`。精确条件、Fedora 真实服务端 A/B 实测与 Deck 验收步骤见 [docs/fast-start-178.md](../docs/fast-start-178.md)。
