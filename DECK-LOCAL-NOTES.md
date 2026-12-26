# Steam Deck 本地部署与排错历史笔记（2026-12-12）

> 归档说明（2026-12-26）：本文件是适配开发早期在 Steam Deck 上的本地实测/排错记录，保留用于排查参考。其中部分问题/流程（SNMP 崩溃、容器构建、仓库获取方式等）后续已修复或变更；当前部署与使用请以 [README.md](README.md)、[docs/deck-deployment.md](docs/deck-deployment.md)、[docs/vibration.md](docs/vibration.md) 为准。本文件已纳入本仓库历史记录。
>
> 原记录中的上游仓库：https://github.com/kamjin3086/dnf90jp-linux-adapter

## 1. 仓库获取（网络绕行）

本机到 github.com 的 TLS 被切断（DNS 走 fake-IP → 伪 198.18.0.x，代理节点全挂）：

```
git clone https://github.com/kamjin3086/dnf90jp-linux-adapter
fatal: unable to access ...: TLS connect error: error:0A000126:SSL routines::unexpected eof
```

改为直连真实 GitHub IP 拉 zip（可复现）：

```bash
curl -o /tmp/dnfjp-main.zip \
  --resolve codeload.github.com:443:140.82.121.9 \
  https://codeload.github.com/kamjin3086/dnf90jp-linux-adapter/zip/refs/heads/main
unzip -q /tmp/dnfjp-main.zip -d /tmp && mv /tmp/dnf90jp-linux-adapter-main ~/Projects/dnf90jp-linux-adapter
```

> 当时（2026-12-12）目录是通过 zip 解压的，没有 `.git`；后续已恢复为正常 git 仓库，当前直接 `git pull` 即可（网络绕行仅作历史记录保留）。

## 2. 环境：Wine

本机原本**没有 Wine**（无 wine64、无 wine flatpak）。装了 Flathub 的 `org.winehq.Wine` 11.0（user 安装）：

```bash
flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
flatpak install --user -y flathub org.winehq.Wine/x86_64/stable
```

**必须加两个 override**，否则 prefix 建不出来（该 flatpak 默认没有 home 访问、且强制 `WINEPREFIX=/var/data/wine`）：

```bash
flatpak override --user --filesystem=home --env=WINEPREFIX=/home/deck/.wine-90jp org.winehq.Wine
```

## 3. make-starter.sh 的坑（Wine 11）

脚本 `[1/4]` 用 `wineboot -w` 初始化 prefix，但 Wine 11 已删除 `-w`（现在只有 `-i/-u`），
命令静默失败 → 报 `prefix 初始化失败`。手工先建 prefix 再跑脚本即可：

```bash
export XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-0 DISPLAY=:0 XAUTHORITY=/run/user/1000/xauth_*  # 按当前会话实际文件
WINEPREFIX=$HOME/.wine-90jp flatpak run --command=wine org.winehq.Wine wineboot -i
```

组装（实测耗时：客户端 22GB 解压约 5 分钟）：

```bash
cd ~/Projects/dnf90jp-linux-adapter
WINE_CMD_ARG=org.winehq.Wine bash make-starter.sh \
  "/home/deck/Downloads/dnf90jp-package/1.7.6-服务端-网页登录版.zip" \
  "/home/deck/Downloads/dnf90jp-package/DNF_JP_90_Full-2026-12-3完整客户端.zip"
```

产物：
- 服务端 → `~/.wine-90jp/drive_c/webver/AradServer/`
- 客户端 → `~/.wine-90jp/drive_c/users/deck/Desktop/Games/dnf-90jp/DNF_JP_90_Full/`
- 存档 → `~/.wine-90jp/drive_c/webver/AradServer/数据库/arad.sqlite3`

## 4. 启动（可用）

```bash
cd ~/Projects/dnf90jp-linux-adapter
export XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-0 DISPLAY=:0 XAUTHORITY=/run/user/1000/xauth_*  # 按当前会话实际文件
WINE_CMD="flatpak run --command=wine org.winehq.Wine" bash tools/web/arad-web.sh up
```

- `XAUTHORITY` 必给，否则 winebrowser 起不来浏览器（日志刷 `Authorization required`）。
- 端口/token 每次随机。拿 token 的办法：`python3 tools/arad-token.py`（扫进程内存里的 64 位 hex），
  或看自动打开的浏览器标签 URL `http://127.0.0.1:<port>/#<token>`。
- **注意** `arad-web.sh` 的 `pids()` 用 `pgrep -f`，若你当前命令行里出现 `ARADServer.exe` 字样，
  `down` 会把你自己的 shell 一起 kill 掉（实测发生过）。

## 5. 已验证的部分（全部通过）

| 步骤 | 结果 |
|---|---|
| `ARADServer.exe` 在 Wine 11 flatpak 下运行 | ✅ |
| 内嵌 Web UI 起监听、自动拉起 Chrome 管理页 | ✅ |
| 授权确认文字（按管理页提示逐字输入） | ✅ POST `/web/v1/acknowledge`（**POST 需要 `Origin` 头**，否则 403 session） |
| 选择客户端目录 | ✅ `client-directory/inspect` → `PUT /api/v1/client-directory`，compatible=true |
| MOD 方案构建（69 mod / 9 包） | ✅ `POST /api/v1/mods/unified/build`，100% |
| 启动服务 | ✅ 100%：`arad-login :7001`、`arad-game :10010`、GM `:17681` 全部就绪 |
| 启动游戏客户端 | ❌ 崩溃（见下） |

## 6. 未通过：客户端 0xC0000005

`start-client` 返回：

```
stage=client-exit-code client_pid=… code=0xC0000005
运行=3918 ms；arad_client_starter.exe 退出码 3221225477
```

三次复现一致（3.9s 左右必崩）。`DNF_JP_90_Full/aradLog/` 里：

- `client-1-bridge.log`：53 个 MOD 特性全部 `advanced`，最后 `BRIDGE_READY version=1 status=15`，
  然后 `PREVENT_MINIMIZE desktop_command=WM_COMMAND/0x019F`。
- `client-*-exceptions-*.log`：先 first_chance `0xC0000005` @ `ARAD.exe+0x28F35D6`，
  再致命 `0xC0000005` @ `ARAD.exe+0x2937890`（eip 就是出错地址，跳进 ARAD.exe 自身代码段）。

旁证：**不经启动器、直接 `wine ARAD.exe` 跑 2 分钟以上不崩**（但停在认证/无窗口状态）。
所以崩溃与 `arad_client_bridge.dll` 注入 + `native-control` 那套 inline hook / 镜像补丁相关，
不是缺失运行库（那不是 0xC0000005）。

已尝试但**无效**：
- 用 Proton 10.0 自带的 wine-10.0 跑整套（`/tmp/wine-proton10.sh`）——Proton 会把 prefix 用户名
  改成 `steamuser`，`C:\Users\` 下多出 `steamuser`，管理页里授权状态读成 false，路子更歪。
- 装 DXVK（Proton 10 自带 dxvk 2.6.2 的 d3d9/dxgi 复制进 prefix syswow64/system32）——崩溃点不变。
  （原文件留了 `*.wine-bak`，想还原：`cp d3d9.dll.wine-bak d3d9.dll` 等）

## 7. 下一步建议

1. **换仓库指定的 Wine Staging**（README 要求 `net.zerody.WineStaging`，但它**不在 Flathub**，
   `flatpak search` 查不到）。要么装系统 Wine Staging（SteamOS 只读根，需 `steamos-readonly disable` + pacman，
   不推荐），要么找该 flatpak 的真实来源（第三方 remote）。
2. 或者把 `aradLog/client-1-bridge.log` + 两份 exceptions 日志提给上游仓库/服务端作者，
   问这批 mod 是否只针对特定 Wine Staging 版本（作者自测是 “Wine 11.21 Staging”）。
3. 若要判定“是 Wine 版本问题还是 mod 补丁与客户端不匹配”：在同一 prefix 下用 Wine 9.0 stable-23.08 分支复测
   （`flatpak install flathub org.winehq.Wine/x86_64/stable-23.08`，需先卸 11.0 或另加 override）比较麻烦；
   更快的判定是找 Windows 机器跑同一套 mod，若 Windows 也崩 → mod/客户端不匹配，与 Wine 无关。

---

# 追加：2026-12-12 上游新增 wine-env 容器（Release wine-env-11.23）实测

## 拉取最新代码

上游已更新（新增 `container/`、README 三选一、`arad-web.sh` 支持 `ARAD_CONTAINER=podman`）。
本机到 github.com 的 DNS 仍是 fake-IP，用真实 IP 绕过：

```bash
curl -o /tmp/dnfjp-main.zip --resolve codeload.github.com:443:140.82.121.9 \
  https://codeload.github.com/kamjin3086/dnf90jp-linux-adapter/zip/refs/heads/main
```

## 下载并加载 release 镜像

```bash
# 资产真实地址（expanded_assets 页里取）：
#   .../releases/download/wine-env-11.23/dnf90jp-wine-env-11.23.tar.zst
curl -L -o ~/Downloads/dnf90jp-wine-env-11.23.tar.zst \
  --resolve github.com:443:140.82.121.4 \
  --resolve release-assets.githubusercontent.com:443:185.199.110.133 \
  https://github.com/kamjin3086/dnf90jp-linux-adapter/releases/download/wine-env-11.23/dnf90jp-wine-env-11.23.tar.zst

sha256sum dnf90jp-wine-env-11.23.tar.zst
#   1a120d6d4698d6da97bc56bf8c5a9249c0d5bc4de1031613ca16b6cab32d7385  ← 与 release 说明一致
zstd -d dnf90jp-wine-env-11.23.tar.zst -c | podman load
#   Loaded image: localhost/dnf90jp-wine-env:latest   3.74 GB
podman run --rm localhost/dnf90jp-wine-env:latest wine --version
#   wine-11.23 (Staging)   Fedora 44
```

SteamOS 自带 podman 6.0.2，无需安装；镜像内 Vulkan（radeon ICD）与 dxvk 2.7.1 都在。

## 新流程的两个 bug（必须手工绕过，建议提 issue）

1. **`make-starter.sh` 容器分支建 prefix 身份不对**
   ```sh
   boot_prefix(){ podman run --rm -e WINEPREFIX="$PREFIX" -e WINEDEBUG=-all -v "$HOME:$HOME" "$IMAGE" wine wineboot ...; }
   ```
   没传 `-e USER -e HOME`，容器里 HOME=/root → prefix 出现 `drive_c/users/root`，
   而运行期 `arad-web.sh` 传的是 `-e USER=$USER -e HOME=/home/$USER`。
   后果：注册表/DPAPI 未按 deck 用户初始化，页面确认授权时报
   `Windows 无法加密登录凭据`（503），日志里是 `err:crypt:CryptProtectData CryptAcquireContextW failed`
   （`HKLM\Software\Microsoft\Cryptography\Defaults\Provider` 整棵缺失）。

   修法（任选）：
   ```bash
   podman run --rm -e WINEPREFIX=$HOME/.wine-90jp -e USER=$USER -e HOME=$HOME -v $HOME:$HOME \
     localhost/dnf90jp-wine-env:latest wine wineboot -u   # 补齐注册表
   ```
   或在脚本 boot_prefix 里补 `-e USER -e HOME`。

2. **首启失败会留下 0 字节 `数据库/arad.sqlite3`，之后永久拒绝启动**
   `SQLite 存档不可用… existing SQLite database must be a nonempty regular file;
   unknown or interrupted initialization is never repaired` → 必须 `rm -rf 数据库/*` 重来。

## 容器实测结果（全新 prefix + 全新客户端解压）

| 环节 | 结果 |
|---|---|
| `ARAD_CONTAINER=podman bash tools/web/arad-web.sh up` | ✅ 管理页 URL 从 `WINEDEBUG=+exec` 日志捕获并打开 |
| 确认授权文字 | ✅（修好 DPAPI 后） |
| 选客户端目录 / 69 MOD 构建 | ✅ `compatible=true`，构建 100% |
| 启动服务 7001 / 10010 / 17681 | ✅ 100% |
| **启动游戏客户端** | ❌ **仍 `0xC0000005`，4.7~5.5s**，`ARAD.exe+0x2937890` |

关键对比：容器 wine 11.23 Staging 与 flatpak wine 11.0 的
`client-N-bridge.log` **都是 41684 字节、内容一致**，崩溃地址也一样。
⇒ **换 wine 版本不改变结果**，问题不在 wine 版本本身，而在客户端 + bridge/Mod 注入链
（或本机图形/字体等环境差异）。另外试过 Wine 虚拟桌面（`HKCU\Software\Wine\Explorer\Desktop=Default`）也无效。

## 现场与回滚

- 旧 prefix（flatpak wine 11.0 时代）：`~/.wine-90jp-wine11.0-bak`（22GB，可删）
- 当前 prefix：`~/.wine-90jp`（容器 wine 11.23 新建，24GB）
- 镜像：`localhost/dnf90jp-wine-env:latest`；`~/Downloads/dnf90jp-wine-env-11.23.tar.zst`
- 停止：`ARAD_CONTAINER=podman bash tools/web/arad-web.sh down`

---

# 结论：0xC0000005 的真正原因 = wine 的 SNMP 取 MAC（已解决）

**根因**（与 `~/DNF70/docs/proton-linux.md §7.4` 完全同一类 bug）：
DNF 客户端启动时用 SNMP 枚举网卡取 MAC。Wine 的 `inetmib1.dll` 自实现走 iphlpapi，
在“第 0 行无 MAC、继续查下一行”的情况下会把一个小整数交给客户端，客户端把它当字符串指针
→ 空指针读 → `0xC0000005`。本例崩在 `ARAD.exe+0x2937890`，时间点固定在启动后 4~6 秒，
与 wine 版本（flatpak 11.0 / 容器 11.23 Staging）无关，所以之前换 wine 环境完全没变化。

**修复**：禁用这两个 wine DLL，让客户端走 GUID 兜底取 MAC：

```bash
export WINEDLLOVERRIDES="mscoree,mshtml=;inetmib1=d;snmpapi=d"
```

已把这一行写进 `tools/web/arad-web.sh` 的默认值（本地补丁，行内有注释；上游脚本原本只有 `mscoree,mshtml=`）。

**验证结果（容器 wine 11.23 Staging + 全新 prefix/客户端）**：

```
start-client → 200
{"status":{..., "client":{"running":true,"instances":1,"instance_accounts":["arad"],"pid":604}}}
窗口：arad.exe「阿拉德战记」1280x800，画面已到「サーバー選択 / カインサーバー」区服选择页
```

对比：禁用前每次都是 `stage=client-exit-code … code=0xC0000005`，5 秒内退出。

**完整启动命令（当前有效）**：

```bash
cd ~/Projects/dnf90jp-linux-adapter
export XDG_RUNTIME_DIR=/run/user/1000 DISPLAY=:0
ARAD_CONTAINER=podman bash tools/web/arad-web.sh up      # 脚本已内置 SNMP 补丁
# 浏览器管理页里：启动服务 → 游戏窗口自动弹出 → 选区页敲空格
```

**顺带**：虚拟桌面（`HKCU\Software\Wine\Explorer\Desktop=Default`）会让游戏窗口黑屏，别开；
之前的黑屏截图就是这个试验导致的，不是崩溃。
