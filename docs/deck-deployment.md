# Steam Deck 部署与游戏模式

> 状态：适配网页登录版。方案原理见 [web-launcher.md](web-launcher.md)。
> 原仓库：<https://github.com/kamjin3086/dnf90jp-linux-adapter>

## 1. 一次性部署（桌面模式）

1. **Wine 环境**：推荐容器镜像（Deck 自带 podman，步骤见 README 部署 1-A：下载 Release `wine-env-11.23` 的 tar.zst 后 `zstd -d … -c | podman load`）；Flatpak `org.winehq.Wine` 可用但有 bridge 注入 0xC0000005 崩溃报告，不首选。
2. **上游资源**：取得服务端网页登录版 zip 与完整客户端 zip（向服务端作者 mem 或发行渠道）。
3. **组装**：

   ```sh
   ARAD_CONTAINER=podman ./make-starter.sh "1.7.6-服务端-网页登录版.zip" "完整客户端.zip"
   ```

   环境落在 `~/.wine-90jp`：服务端在 `drive_c/webver/AradServer/`，
   客户端在 `drive_c/users/<用户名>/Desktop/Games/dnf-90jp/DNF_JP_90_Full`。

4. **首次启动**（建角色留到这里做一次）：

   ```sh
   ARAD_CONTAINER=podman bash tools/web/arad-web.sh up
   ```

   首次约 3 分钟（含 MOD 构建）。浏览器弹出后按页面指引走：
   授权文字 → 客户端目录选 `C:\Users\<用户名>\Desktop\Games\dnf-90jp\DNF_JP_90_Full` →
   初始化 MOD → 启动服务 → 游戏窗口自动弹出 → **桌面模式用键鼠建一个角色** → 停止全部。

   > 建角色面板对合成点击不响应，必须真实输入；建完后日常游玩不再经过这个面板。

5. 备份一次 `~/.wine-90jp/drive_c/webver/AradServer/数据库/`（角色、进度、MOD 配置都在里面）。

## 2. 游戏模式一键启动

> 现成启动器见 [`deck/README.md`](../deck/README.md)：`deck/dnf-start.sh` 默认模式=游戏模式（自动起服务+客户端），
> `--web` 模式=桌面管理页（勾选/构建 MOD）。桌面快捷方式用 `deck/install-desktop-shortcut.sh` 安装。
> 下面的手写脚本仅作原理参考。

把下面脚本存为 `~/play-90jp.sh`，在 Steam 里"添加非 Steam 程序"指向它：

```sh
#!/bin/sh
export ARAD_PREFIX="$HOME/.wine-90jp"
export ARAD_CONTAINER=podman
REPO="$HOME/dnf90jp-linux-adapter"     # 本仓库位置

bash "$REPO/tools/web/arad-web.sh" up &
UP_PID=$!

# 等游戏窗口出现
for i in $(seq 1 150); do
  W=$(xdotool search --name "阿拉德" 2>/dev/null | head -1)
  [ -n "$W" ] && break
  sleep 5
done

# 窗口关闭后级联清理（游戏退出 → 停服务）
wait $UP_PID 2>/dev/null
bash "$REPO/tools/web/arad-web.sh" down
```

要点：

- **浏览器页**：`up` 时自动弹出。游戏模式下若浏览器抢占前台，用 `···` 菜单切回游戏，
  或直接关掉浏览器标签——服务已起好，页面只是控制台。
- **Flatpak 浏览器打不开链接时**：装好默认浏览器，或给 Flatpak 放行
  `org.freedesktop.portal.OpenURI`（`flatpak override --user --talk-name=org.freedesktop.portal.Desktop net.zerody.WineStaging` 视打包而定）。
- **手柄**：Steam Input 把 A/BACK 映射为空格/回车即可推进选区→频道→角色页；
  进图后按桌面惯例映射键鼠。
- 游戏窗口为 802×600 固定分辨率，gamescope 会自动放大居中。

## 3. 存档备份与恢复

- **备份**：先 `arad-web.sh down`（脚本做 WAL checkpoint），然后拷走整个
  `数据库/` 目录即完整备份。更省事：拷走整个 `AradServer/` 目录。
- **恢复**：拷回原位置，直接 `up`。
- **换 Deck**：`AradServer/`（含数据库）+ 客户端目录两样拷过去即可，无机器绑定。

## 4. 崩溃恢复

- 任何异常状态：`down` 再 `up` 即回到已知良好状态（`down` 无条件清理残留进程）。
- 游戏窗口自己退了（选区页闲置 5 分钟属正常）：回管理页重新"启动游戏"，或重跑启动脚本。
- 服务起不来：看 `/tmp/arad-web.log`；最常见原因是客户端目录没选对（见 web-launcher.md 坑表）。

## 5. 资源预算（实测）

服务端 + 客户端合计约 3.2–3.5 GB RSS；Deck 16 GB 内存富余充足。
全冷启动（含首次 MOD 构建）约 3–8 分钟，热启动约 1 分钟。
