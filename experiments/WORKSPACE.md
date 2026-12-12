# 90JP 工作空间入口

## [主计划：90JP 1.7.5 原版 WinUI 启动器 → Wine / Proton](PLAN-WINUI-175.md)

**后续工作先读主计划。** 内含两条路线的当前证据、2026-12-09～12-18 建议排期、阶段门、止损条件和文件索引。**P0 对照已完成，本地修复轮 01 已启动**；先跑干净 `ultimate-sync` 基线，再选一个可独立回归的缺口。`wine-uwp` 备用且旧实验冻结，两条路线均未通过绘制门。进展和卡点见主计划顶部「状态简记」。

[Windows 1.7.5 报告](.proton-probe/windows-175-01/REPORT.md)保留原生 MOD 开关回滚和关窗停服证据。[Windows 构建 + Deck 无 UI 运行的拆分方案](.proton-probe/deck-split-validation.md)已暂停，不是下一步。

## 清理边界与恢复

- 保留两版原包、PDF、校验清单、报告引用的截图、进程/构建日志、探针源码、现有 VM 覆盖盘，以及当时挂载的 `ARAD175.iso`（已于 2026-12-09 按下方记录清除，可重新打包）。`SteamDeck-copy/` 和 `.vm90/` 为旧对照，不是 1.7.5 输入。
- `.workspace-history/moved-screenshots.tsv` 记录两个 Windows 实验里归档的 495 张过程截图，原文件可按清单移回；默认不纳入下一轮检索。
- 移除了未挂载、可重建的 1.6.1 传输光盘 `.proton-probe/windows-ab-01/original.iso`（14,069,618,688 B）。原包与 `windows-ab-01/media/` 均保留；若确需恢复介质，可从该展开目录重新生成 `ARAD90_ORIGINAL` 的 Joliet ISO。
- 旧 Wine 树、prefix 和镜像保留在原位置，防止破坏活动进程或丢失唯一状态。不要从项目根目录递归索引整套归档、解包和 prefix；按上面的路径定位源码和报告即可。

- 已删除 `.vm90/media/`：客户端 9,468 项、服务端 1,591 项均与保留的 1.6.1 解包逐文件 SHA-256 一致，PDF 也与根目录原件相同。保留 `.vm90/win10-arad90.qcow2` 和旧探针介质。

## 清理记录 · 2026-12-09

- 删除旧版：`完整客户端-2026-11-08 刃影+龙袍合并/DNF_JP_90_原版.zip`（12 468 234 439 B）、`1.6.1-服务端.zip`（332 640 458 B）。1.6.1 内容仍可从 `DNF_JP_90_原版/`、`windows-ab-01/media/DNF_JP_90_原版`、`windows-ab-01/media/AradServer` 取得。
- 硬链接去重：`tools/dedupe-hardlinks.py`（运行日志 `tools/logs/dedupe-run.log`，逐条清单 `.workspace-history/dedup-hardlinks-20261209-105720.tsv`）。238 576 个文件改为指向同一 inode，消除逻辑重复 269.6 GiB，/home 可用 22 GiB → 134 GiB。没有删除任何文件，每条路径字节不变，随机抽样 40 对链接校验一致；脚本只处理 30 分钟未修改的文件，正在跑的 repair-01 探针未受影响。
- 目录逻辑占用 471G → 196G：`ultimate-01` 226G → 17G，`SteamDeck-copy` 14G → 90M（与 `DNF_JP_90_原版/` 共用 extent），`windows-ab-01` 31G → 18G。共享 extent 只被 `du` 记给先遍历到的路径，估剩余体积改看下面的独占清单；也意味着现在删掉任一份重复副本几乎不再回收空间。
- 判定标准改为「能不能用其他材料还原」。按此已清掉两份可还原介质（逻辑 30.6 GiB，但 ISO 在 btrfs 上原本就被 zstd 压过，实际只换回约 10 GiB）：
  - `.proton-probe/windows-175-01/ARAD175.iso`（24 042 303 488 B）本来就是 xorriso 从 `windows-175-01/media` 打包出的数据盘（`iso-build.log`）。实测 ISO 内 11 399 个文件与 `media/` 同名同大小，随机抽样 4 个文件从 ISO 里解出后 SHA-256 一致。要用时重打包：`xorriso -as mkisofs -R -J -V ARAD175 -o .proton-probe/windows-175-01/ARAD175.iso .proton-probe/windows-175-01/media`（只重建内容层，时间戳与扇区布局不会跟原件逐字相同）。
  - `.proton-probe/uwp/win11-eval.iso`（7 092 807 680 B，SHA-256 `a61adeab895ef5a4db436e0a7011c92a2ff17bb0357f58b13bbc4062e535e7b9`）= Windows 11 Enterprise Evaluation（build 2025-09-16），公共下载；项目实际用到的 DLL 已 harvest 进 `uwp/win11/`（997M）和 `uwp/route3-handle/drive_c/windows/system32/`。eval 频道会换 build（文件日期 2025-09-16 对应 25H2 Ent Eval / 26200.6584，而 Eval Center 当前挂的是更新版），所以重新下载后比对上面 SHA-256，对不上就是换了 build，必要时找归档镜像。
- 判定为**暂不可还原、继续保留**：`windows-175-01/windows-175.qcow2`（P1-B 备用资产，唯一 VM 增量）、`windows-ab-01/windows-test.qcow2`（REPORT.md 要靠 `qemu-nbd -r` 离线复查）、`.vm90/win10-arad90.qcow2`（旧 Win10 对照机状态）、`uwp/route3-native/overlay.qcow2`（wine-uwp 备用路线的 guest 状态）。四个都是 `~/vm/win10/disk.qcow2` 的覆盖盘，删覆盖盘不动母盘，但增量内容无从重得。`完整客户端-2026-12-03 …/DNF_JP_90_Full-2026-12-3完整客户端.zip`（20.1G）也留着：它是当前输入原包、`windows-175-01/archives.sha256` 的锚点，`media/Client175` 只是它的展开件。`engine-valve`、`engine-exp`、`cross`、`wine-staging`、`compat-*`、`uwp/version-audit`（合计约 5G）虽然可下载，但 12-09 仍在读写，不动。
- 磁盘成本提醒：qcow2 与 zip 是不可压缩数据，是剩下的真实占用；可压缩介质（ISO）的 `du` 数字会明显大于实际。当前 /home 可用 143 GiB（本轮开始前 22 GiB）。
