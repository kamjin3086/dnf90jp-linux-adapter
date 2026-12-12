# G1 运行日志：无头链路直达游戏大厅（2026-12-11 晚）

结果：**成功**。纯 HTTP 无头链在 Linux/Wine 上把 1.7.6 单机推到**角色选择界面（0/128）**，
交互输入（xdotool → Wine → DirectInput）可翻页、点击、进图。

## 环境与前置（一次设定）

- Wine 11.21 Staging，prefix `.proton-probe/g2/pfx`，Xvfb `:79`（1024x768）
- 布局：`C:\dnf\启动器`（control+MOD+server）、`C:\dnf\数据库`（SQLite+state）、
  客户端 `C:\Users\alt\Desktop\Games\dnf-90jp\DNF_JP_90_Full`
- MOD zip 9 个位于 `C:\MOD`（builtin root `C:\dnf\启动器\MOD`）
- **本地补丁（仅测试 prefix 副本，原件未动）**：`arad-control.exe`
  @0x140a8f76f `48 39 CB`(cmp)→`48 85 C9`(test rcx,rcx)、
  @0x140a8f772 `75 15`(jne)→`74 43`(jz→0x140a8f7b7 OK)。
  语义：checkIdentity 在 **expected 身份为空串** 时直接放行；已绑定时保持强校验。

## 409「单机存档身份已变化」根因（本轮攻克的最后门槛）

结论（gdb 动态实证 + 排除法）：
1. 校验函数 `0x140a8f740(store, expected)`：expected 取自动态观察恒为 **空串**
   （ptr=0,len=0）；current = `join("ARAD standalone login v1", server_root, db_id32, "|")`，
   空≠current → 409。GET `/api/v1/standalone/account` 回显的 `scope` 就是 current。
2. expected 属 control **内存态**，非持久数据：VM 的 DB（含 WAL）、全部 24 个
   `runtime_configurations`、launcher.json（account/token 同为空）、mod.json、
   数据库目录全文件、UTF-16 编码全文检索——均无该字符串。
3. 全新生库实验：删除 arad.sqlite3 后由当前 control 进程重建（identity/builtin 自建行都重建），
   expected 仍为空 → **建库/绑定动作也不填它**。
4. VM 反证：VM GUI 正常工作时，纯 HTTP 调 `standalone/account`/`start-game` 得到
   「原生界面会话无效或此入口无权访问」→ 这些入口在 native 模式只属于 GUI 的桌面会话；
   无头(-native=false)模式打开 HTTP 面，但 expected 绑定动作只存在于 GUI 桌面握手。
5. 结论：GUI(NativeAOT, Wine 上不可运行) 的桌面会话绑定是唯一原生填入口；
   无头路线必须补一个「等价放行」——即上述最小补丁（不绕登录票据/存档校验本身）。

## 通过的链路（本轮实际命令序）

```
ctl-start.sh   # wine64 arad-control.exe -native=false -root C:\dnf\启动器\server -state-dir C:\dnf\数据库\state\launcher
               # + launcher presence keepalive（控制重启后必须重挂——已修 ctl-start.sh）
PUT  /api/v1/client-directory  {"path":"...DNF_JP_90_Full"}        [launcher] ✓
POST /api/v1/mods/unified/rescan  {}                               [gm]      ✓ rev=ad9cc68c…
GET  /api/v1/mods/unified                                          [gm]  collections+revision
PUT  /api/v1/mods/unified/selection {revision, collections[...]}   [gm]      ✓ (2 模块选中)
POST /api/v1/mods/unified/preflight {}                             [launcher] ✓ target=beef3202…
POST /api/v1/mods/unified/build {}                                 [gm]      ✓ Script.mod.pvf 完成
POST /api/v1/actions/start-server  {}                              [launcher] ✓ login:7001 + game:10010 + GM:17681
POST /api/v1/actions/start-game    {}                              [launcher] ✓ 无 409
→ starter 拉起 ARAD.exe + bridge + GAME_LOGIN 票据(64hex, account=arad)
→ session: client.running=true instances=1 instance_accounts=["arad"]
```

注意顺序：**build 必须在所有游戏服务停止时进行**（"模组操作正在进行…请先停止游戏和服务端"）；
start-server 会跑 preflight 的 17681 内部 GM 通道检查——若 :17681 被上一代 control 的
**残留 game 进程**占用（旧自签证书），会得到
`tls: certificate signed by unknown authority`；杀残留后新建即恢复。
（证书随 control 会话生成，跨代残留进程一律失效——无头守护必须保证干净启停顺序。）

## 交互验证（Xvfb :79 + xdotool）

- 鼠标：hover/点击按钮有响应（按钮高亮状态变化）
- 键盘：`xdotool windowfocus <win> key space` 生效（裸 key 不聚焦时无效）
- 页面推进：选服(カイン/ディレジェ) → 频道选择(ch10 冰霜之森 Lv81-16 EVENT) →
  **角色选择 0/128**（活动横幅、组队等级 UI 都正常渲染）
- 截图：`shots/g1-server-select.png` `g1-channel-select.png` `g1-character-select.png`

## 已知边角与下一步

- `mods/unified/prepare` 字段名未知（`expected_revision` 报 unknown field），不阻塞（build 直接可用）
- native=true 时纯 HTTP 大量入口 403（`原生界面会话无效`）——headless 部署必须用 `-native=false`
- 补丁位置只有一个：checkIdentity 空 expected 分支；若要"零补丁"路线，需逆向 GUI 桌面握手
  （可能性低性价比）
- 下一步：把上面命令序固化为单文件守护脚本（含干净 stop / 崩溃恢复 / 残留进程回收）→ Deck 集成

## 追加：角色创建按钮（小遗留）
- 角色选择页键盘(空格)链路完全正常；「创建角色」按钮 hover 高亮响应，但 XTEST 合成点击
  与 Insert/Home 都未触发打开创建面板（与 E4 在 VM 上遇到的游戏窗口输入路由怪癖同源：
  需要 WM 前台状态或 scan-code 级注入；VM 上用 cua-driver/SendInput 成功创建过 TEST4E4 并进城）。
- 不影响 G1 结论：到厅 + 交互推进（选服→频道→角色页）已验证。
- 收尾建议：正式守护方案里把创建角色留给首次运行用真实前端（或补 raw input 注入工具）。
