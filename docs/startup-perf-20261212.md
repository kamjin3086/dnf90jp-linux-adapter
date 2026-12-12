# 启动性能基准 + Web API 契约（2026-12-12 实测）

背景：Deck 反馈启动慢。本文档是在 x86 主机（AMD Ryzen AI MAX+ 395，32 线程，PCIe4 NVMe，
Wine 11.21 Staging，干净 prefix + 未修改 web 版 1.7.6）上实测的记录，作为 Deck 对比基线。
**所有结论来自实测**，标注处除外。

## 1. Web 版 HTTP API 契约（headless 脚本驱动必读）

服务端随机端口，token 通过"打开浏览器"的 URL fragment 传递：`http://127.0.0.1:<PORT>/#<64hex>`。

| 要点 | 说明 |
|---|---|
| 会话头 | 每个请求必须带 `X-ARAD-Session: <token>`（不是 Bearer，不是 cookie-only） |
| POST 校验 | 必须带 `Origin: http://127.0.0.1:<PORT>` 和 `Referer: .../`，否则报"网页会话已失效" |
| POST body | 需要 `-H 'Content-Type: application/json'`；无 body 的 POST 报 `JSON 请求无效：EOF`（start-client 用 `-d '{}'`） |
| 握手 | 任何操作前先 `GET /web/v1/bootstrap`（返回 `acknowledged/client_selected/needs_mod_upgrade` 等），**服务端刚起 1~2s 内调用可能失败，重试到返回 acknowledged 字段** |
| 启动过早 | 服务尚未就绪时 POST start-server 会返回 `service_transition`（"正在打开 SQLite 并准备独立存档"），**必须重试**；连续重启多个服务端实例（抢存档）会延长该状态 |
| 端点 | `/api/v1/session`（总状态）、`/api/v1/actions/start-server`、`start-client`、`/api/v1/launch-progress`（进度/失败详情）、`/api/v1/mods/*`、`/web/v1/acknowledge` |
| 一次性消耗 | 真实浏览器打开 URL 即建立会话；脚本驱动时建议用假 xdg-open 截留 URL（见脚本），避免真浏览器抢 token |

无头截 token 方法：PATH 前置一个假 `xdg-open`（`echo "$1" >> urlfile`），winebrowser 会调用它。

## 2. 启动耗时实测（arad-game = 游戏服务端，checkpoint 来自其 game.log）

| 阶段 | run1 冷启动* | run2 热启动 |
|---|---|---|
| ARADServer 起 + 监听 | ~1s | ~1s |
| start-server → 7001+10010 全听 | **~30s** | **~28s** |
| 其中 Top5 阶段（相邻 checkpoint 差值） | 地下城目录 11.0s；并行资源 2.7s；并行资源 2.2s；旧副本兼容 2.1s；每日挑战 1.6s | 地下城目录 **12.3s**；并行资源 2.6s；并行资源 2.4s；旧副本兼容 2.0s；并行资源 1.3s |
| 客户端拉起（服务就绪后 ~1s 自动） | +1s | +1s |

\* run1 前 `drop_caches`。冷/热只差 8% → **瓶颈是 CPU（单线程阶段为主），不是磁盘/缓存**。
完整 checkpoint 数：169 条/次；`elapsed_ms` 最大值 = 服务端加载总时长（30.4s / 27.9s）。

## 3. 进程指标

- `arad-game.exe`（游戏服务端）：启动期 RSS 峰值 **3.08GB**（VmHWM），稳定后 ~2.2GB；启动期平均 CPU ~125%
- `arad-login.exe`：RSS ~49MB，CPU 低
- `-pvf-startup-mod-key`：两次启动相同（`7098025d…e791`）＝当前 MOD 选择集合的哈希，**换 MOD 方案才会变**
- `数据库/state/launcher/cache/pvf-startup/`：11 个文件；第二次启动时所有 `.bin` 的 **atime 更新**（证明启动走了 pvf-startup 缓存读取），文件数不变
- 客户端窗口 5 分钟无输入自动退出（exit 0）属设计行为

## 4. 关键发现：编排器启动超时在快机器上也会触发 ⚠️

本机 32 线程都出现过：`launch-progress` 报
`启动失败：频道 10 等待 127.0.0.1:10010（已完成 32/40，待完成衣柜预览/决斗场/装扮资源）`，
而 arad-game 实际在 ~28-30s 后加载完成、端口正常监听。**即编排器对 start-server 的等待窗口
短于服务端实际完整加载时间**（本例超时后服务端仍自行完成，属"假失败"）。

推论（未实测，待 Deck 数据验证）：
- Deck（Zen2 4c/8t，单线程约为本机 40-60%）总时长可能 60-90s+，更容易顶穿超时 → 表现为"启动失败"但服务端实际活着，或反复重试雪上加霜
- 包装脚本建议：**不要信 actions 返回码，轮询 `ss -ltn` 的 7001/10010 或 launch-progress 进度百分比**作为就绪判据；遇 `service_transition` 重试；不要在超时后立即 kill 重来（会触发存档接管，见上）
- 若 Deck 的慢集中在"地下城目录"阶段（本机 12s 单线程大头），说明是 CPU 频率问题而非 IO/缓存/配置遗漏

## 5. 复测脚本

`tools/perf/`：`perf_run2.sh`（全自动冷/热测量）、`run3b.sh`（launch-progress 跟踪）、
`setup_browser.sh`（wine 默认浏览器关联，桌面模式首次配置用）。脚本内路径按主机环境写死，
Deck 上按前缀路径调整；核心是上面的 API 契约，脚本只是参考实现。

## 6. 主机环境本次踩过的坑（供脚本化参考）

1. wine 前缀无默认浏览器 → 服务端弹"无法打开浏览器"，token 卡死。修法：`setup_browser.sh`
   （HKCR http/https → winebrowser）或假 xdg-open。
2. 真浏览器打开 URL 即消费会话，curl 再拿同 token 报会话失效 → 无头模式务必假 xdg-open 截留。
3. 新 prefix 的 wineboot 需完整跑完再放 syswow64；`wine wineboot` 而不是裸 `wineboot`（后者在部分发行版异常返回）。
4. 数据库钉死客户端路径 `C:\Users\alt\Desktop\Games\dnf-90jp\DNF_JP_90_Full`（starter 内 baked）。
5. 反复强杀 ARADServer 后新实例进入存档接管状态（service_transition 变长），温和停止用 WAL checkpoint 后再杀。

## 7. pvf-startup 缓存实测补充（回应 Deck 侧问题）

`ls -luR 数据库/state/launcher/cache/pvf-startup/` 对比（见 evidence/cache_before_run2_warm.txt）：
run2 启动时全部 `.bin` **atime 从 18:58 → 19:17 更新**（run1 是 18:57/18:58 写入），
文件数 **11 → 11 不变**。即：该缓存首次运行时建立，之后每次启动读取消费，不重建。
主文件 `pvf-startup-0ecf01f8….bin` 24.9MB，其余 4 个 1.3–22.7MB。
→ 若 Deck 上该目录文件缺失/atime 不更新，说明启动没吃到缓存，是配置问题不是硬件问题。
