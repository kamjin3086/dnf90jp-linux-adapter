# Steam Deck 实机验证记录：wine-env 容器（2026-12-12）

> 目的：验证 Release [`wine-env-11.23`](https://github.com/kamjin3086/dnf90jp-linux-adapter/releases/tag/wine-env-11.23)
> 的容器镜像在**真实 Steam Deck（SteamOS，非虚拟机）**上能跑完整链路：
> 起服务 → 浏览器管理页 → 授权/选目录/构建 MOD → 启动服务 → 客户端进游戏 → 建角色 → 大厅。
>
> 本文顺带记录两处必须绕过的坑：**wine 的 SNMP 取 MAC 崩溃**（已修，见脚本默认值）与
> **容器方式创建 prefix 的身份不一致**（已修，见 `make-starter.sh`）。

## 1. 环境

| 项 | 值 |
|---|---|
| 机型 | Steam Deck（`Galileo`，AMD Custom APU 0932） |
| 系统 | SteamOS 3.9.5（`holo`），build 20261023.100，内核 `7.2.7-valve2-2-neptune` |
| 桌面 | KDE Plasma（KWin 6.7.3，X11 经 Xwayland，1280×800） |
| 容器 | podman 6.0.2（SteamOS 自带，未额外安装） |
| 镜像 | `localhost/dnf90jp-wine-env:latest`，`sha256:0a847cb5…9023a`，3.74 GB |
| 镜像内 wine | `wine-11.23 (Staging)`，Fedora 44 |
| 服务端 zip | `1.7.6-服务端-网页登录版.zip`（2026-12-12 构建） |
| 客户端 zip | `DNF_JP_90_Full-2026-12-3完整客户端.zip` |
| prefix | `~/.wine-90jp`（本次为**全新创建**，客户端 22 GB 全新解压） |

镜像资产校验：`sha256sum dnf90jp-wine-env-11.23.tar.zst` =
`1a120d6d4698d6da97bc56bf8c5a9249c0d5bc4de1031613ca16b6cab32d7385`，与 Release 说明一致。

## 2. 步骤

```bash
zstd -d dnf90jp-wine-env-11.23.tar.zst -c | podman load

ARAD_CONTAINER=podman ./make-starter.sh \
  "1.7.6-服务端-网页登录版.zip" "DNF_JP_90_Full-2026-12-3完整客户端.zip"

export XDG_RUNTIME_DIR=/run/user/1000 DISPLAY=:0
ARAD_CONTAINER=podman bash tools/web/arad-web.sh up
```

管理页：

1. 逐字输入授权确认文字；
2. 客户端目录选 `C:\Users\<用户名>\Desktop\Games\dnf-90jp\DNF_JP_90_Full`；
3. 初始化 MOD（69 项，约 20 s）；
4. 点"启动服务"（冷启约 2 分钟，`arad-login:7001` / `arad-game:10010` / GM `:17681`）；
5. 客户端自动启动，选区页敲空格 → 频道选择 → 角色选择 → 创建角色 → 进大厅。

## 3. 结果：全链路通过

| 环节 | 结果 |
|---|---|
| 管理页起监听 + 自动打开浏览器 | ✅ |
| 授权文字 / 客户端目录 / 69 MOD 构建 | ✅ |
| 启动服务（7001 / 10010 / 17681） | ✅ 100% |
| 客户端启动并认证成功 | ✅ `start-client` 返回 200，`client.running=true` |
| 区服选择 → 频道选择（服务端下发频道列表）→ 角色选择 | ✅ |
| 创建角色 → 进入大厅 | ✅ |

启动界面（区服选择）：`evidence/shots/deck-20261212-launch.jpg`

![启动界面](../evidence/shots/deck-20261212-launch.jpg)

进入大厅：`evidence/shots/deck-20261212-lobby.jpg`

![大厅](../evidence/shots/deck-20261212-lobby.jpg)

`launch-progress` 终态：

```
{"action":"start-client","done":true,"failed":false,"stage":"complete",
 "phase":"启动完成","detail":"客户端与所选 DLL 已完成初始化","percent":100}
```

> 只用这两张图是因为它们分别代表"客户端能起来并握手成功"和"整套服务端逻辑跑通（进图前的最终态）"。

## 4. 关键坑：wine 的 SNMP 取 MAC 会让客户端空指针崩（0xC0000005）

**现象**：点"启动服务"后客户端 4~6 秒退出，管理页报

```
stage=client-exit-code client_pid=… code=0xC0000005
退出码 3221225477；arad_client_starter.exe 运行 3.9~5.5 s 后退出
```

`ARAD.exe` 侧异常日志（`DNF_JP_90_Full/aradLog/client-N-exceptions-*.log`）：

```
exception event=2 … code=0xC0000005 address=02D37890 module=ARAD.exe base=00400000 rva=02937890
frame event=2 index=7 … address=02CF3951 module=ARAD.exe rva=028F3951
```

bridge 侧 53 个 MOD 特性全部 `advanced`、`BRIDGE_READY version=1 status=15` 之后才崩 —— 不是 MOD 注入失败。

**关键对照**：flatpak `org.winehq.Wine` 11.0 与容器 wine 11.23 Staging 两套环境，
`client-N-bridge.log` 都是 41684 字节、崩溃地址一致 —— **与 wine 版本无关**。

**根因**：客户端启动时用 SNMP 枚举网卡取 MAC。wine 的 `inetmib1.dll` 是自实现（走 iphlpapi
拿网卡表），在"第 0 行没有 MAC、还要继续查下一行"的情况下，会把一个小整数当结果交给客户端，
客户端把它当**字符串指针**解引用 → 空指针读（`0xC0000005`）。

同类问题在 DNF70 客户端上已有归档记录（`DNF70_v50.exe+0x97d556`，`movzx edx, BYTE PTR [esi+ebx]`，
`esi=0x2`，栈上有 `inetmib1.dll` / `snmpapi.dll`），机制一致。

Deck 上 `wlan0` 本身 MAC 正常，但存在一个全局 TUN（clash `Meta`，`link/none` 无 MAC），
SNMP 表里"无 MAC 的行"很可能就是它；只要走 wine 的 SNMP 路径就会踩到。

**修复**：`tools/web/arad-web.sh` 默认禁用这两个 DLL，客户端自动走 GUID 兜底取 MAC：

```sh
export WINEDLLOVERRIDES=${WINEDLLOVERRIDES:-mscoree,mshtml=;inetmib1=d;snmpapi=d}
```

复现失败版本（供对照）：`WINEDLLOVERRIDES="mscoree,mshtml=" ARAD_CONTAINER=podman bash tools/web/arad-web.sh up`

## 5. 顺带修掉的两个容器流程问题

| 问题 | 现象 | 处理 |
|---|---|---|
| `make-starter.sh` 容器方式建 prefix 时没传 `USER`/`HOME` | prefix 用容器内 root 身份创建（`drive_c/users/root`），运行期却是 `-e USER=$USER`；注册表/DPAPI 未按该用户初始化 → 页面确认授权报 `Windows 无法加密登录凭据`（503），日志 `err:crypt:CryptProtectData CryptAcquireContextW failed`，`HKLM\Software\Microsoft\Cryptography\Defaults\Provider` 整棵缺失 | 已在 `boot_prefix()` 里补 `-e USER`/`-e HOME` |
| 首启失败会留下 **0 字节** `数据库/arad.sqlite3` | 之后服务端永久拒绝启动：`existing SQLite database must be a nonempty regular file; unknown or interrupted initialization is never repaired` | 非脚本问题；遇到时 `rm -rf 数据库/*` 重来 |

## 6. 已知限制（本机实测）

- 选区页停留约 5 分钟无操作客户端会正常自退（防挂机），从管理页再启动即可；
- 创建角色面板需要真实键鼠输入（DirectInput 需 scancode 级注入，合成点击无效）；
- 不要把 wine 配成虚拟桌面（`HKCU\Software\Wine\Explorer\Desktop=Default`）：客户端会白/黑屏不可见
  （排错时试过，不是崩溃，但不可用）。
