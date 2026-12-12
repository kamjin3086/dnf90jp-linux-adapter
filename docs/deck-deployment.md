# Steam Deck 部署与游戏模式

> 状态：适配网页登录版。方案原理见 [web-launcher.md](web-launcher.md)。

## 1. 一次性部署（桌面模式）

1. **Wine**：Discover 安装 **Wine (Staging)**（Flatpak）。
2. **服务端**：解压 Release `v1.7.6-web-starter` 到如 `~/arad/`。
3. **客户端**：完整客户端 zip 解压到
   `~/.wine-90jp/drive_c/users/user/Desktop/Games/dnf-90jp/DNF_JP_90_Full`（平铺，内有 `ARAD.exe`）。
4. **首次启动**（桌面模式，建角色留到这里做一次）：

   ```sh
   ARAD_PREFIX=~/.wine-90jp \
   WINE_CMD="flatpak run --command=wine net.zerody.WineStaging" \
   bash arad-web.sh up
   ```

   首次约 3 分钟（含 MOD 构建）。浏览器弹出后按页面指引走：授权文字 → 启动服务 →
   游戏窗口自动弹出 → **在桌面模式用键鼠建一个角色** → 之后停止全部。

   > 建角色面板对合成点击不响应，必须真实输入；建完后日常游玩不再经过这个面板。

5. 备份一次 `~/arad/…/数据库/`（此后角色、进度、MOD 配置都在里面）。

## 2. 游戏模式一键启动

把下面脚本存为 `~/arad/play.sh`，在 Steam 里"添加非 Steam 程序"指向它：

```sh
#!/bin/sh
export ARAD_PREFIX="$HOME/.wine-90jp"
export WINE_CMD="flatpak run --command=wine net.zerody.WineStaging"
DIR="$HOME/arad/启动器/web"

bash "$HOME/arad/arad-web.sh" up &
UP_PID=$!

# 等游戏窗口出现（Flatpak Wine 的窗口标题含游戏名）
for i in $(seq 1 150); do
  W=$(xdotool search --name "阿拉德" 2>/dev/null | head -1)
  [ -n "$W" ] && break
  sleep 5
done

# 窗口关闭后级联清理（游戏退出 → 停服务）
wait $UP_PID 2>/dev/null
bash "$HOME/arad/arad-web.sh" down
```

要点：

- **浏览器页**：`up` 时自动弹出。游戏模式下若浏览器抢占前台，用 `···` 菜单切回游戏，
  或直接关掉浏览器标签——服务已起好，页面只是控制台。
- **Flatpak 浏览器打不开链接时**：`flatpak run org.mozilla.firefox` 装好默认浏览器，
  或给 Wine 容器 `--talk-name=org.freedesktop.portal.OpenURI`。
- **手柄**：Steam Input 把 A/BACK 映射为空格/回车即可推进选区→频道→角色页；
  进图后按桌面惯例映射键鼠。
- 游戏窗口为 802×600 固定分辨率，gamescope 会自动放大居中。

## 3. 存档备份与恢复

- **备份**：先 `arad-web.sh down`（脚本做 WAL checkpoint），然后整个 `数据库/` 目录
  拷走即完整备份（含角色、MOD 选择、构建计划）。更省事：备份整个 `AradServer/` 目录。
- **恢复**：解压/拷回原位置，直接 `up`。
- **换 Deck**：`AradServer/` + 客户端目录两样拷过去即可，无机器绑定。

## 4. 崩溃恢复

- 任何异常状态：`down` 再 `up` 即回到已知良好状态（`down` 无条件清理残留进程并校验端口）。
- 游戏窗口自己退了（选区页闲置 5 分钟属正常）：回到浏览器页面重新"启动游戏"，
  或重跑 `play.sh`。
- 服务起不来：看 `arad-web.sh` 输出与 `%LOCALAPPDATA%` 对应 Wine prefix 内日志；
  最常见原因是客户端路径不对（见 web-launcher.md 坑表）。

## 5. 资源预算（实测）

服务端 + 客户端合计约 3.2–3.5 GB RSS；Deck 16 GB 内存富余充足。
全冷启动（含首次 MOD 构建）约 3–8 分钟，热启动约 1 分钟。
