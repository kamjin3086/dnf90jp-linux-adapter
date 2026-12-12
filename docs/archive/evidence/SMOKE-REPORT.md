# 1.7.6 Wine 冒烟验证记录（2026-12-10 夜）

隔离工作区：`.analysis/smoke-176/`（全部为副本，未动原包/原 prefix）。
前缀：`smoke-176/pfx`（wine-11.21 Staging，全新 wineboot）；运行树：`pfx/drive_c/dnf/{启动器,数据库}`
（**必须放 prefix 内 C:\ 路径**：控制程序对状态目录做 `EvalSymlinks` 校验，放 `Z:\` 下必挂）。

## 已验证结论（按时间顺序）

1. **控制程序可无头运行**
   `wine64 arad-control.exe -native=false` → `[startup][READY] component=launcher`、
   SQLite 连接成功（自动建 `数据库/arad.sqlite3`，identity=`c350801478db5dc619dc1f81cce0f82a`）、
   输出 `ARAD launcher: https://127.0.0.1:<随机端口>/`。
   `-print-security-profile` → `{"name":"windows-share","auth_required":false}`。
2. **官方无头开关存在**：`--help` 全量参数：`-listen 127.0.0.1:17680 -native(默认true) -start-server
   -root(默认..) -state-dir -server-host -bind-host -pvf -player-only -no-browser -print-security-profile`。
3. **防孤儿机制**：READY 后 30s 无 GUI 连接 → `[shutdown][PROGRESS] reason=no-desktop-windows`，
   回收全部受管服务后干净退出。日志 `smoke-176/control*.log`。
4. **桌面授权凭据可离线解密**（`tools/wine_dpapi_decrypt.py`）：
   `数据库/state/launcher/native-control.json` 的 `credentials` = Wine-DPAPI
   （3DES-CBC，SHA1(user+NUL ∥ "I'm hunting wabbits" ∥ salt ∥ `ARAD-NATIVE-CONTROL-V1`)，
   CryptDeriveKey-HMAC 扩展，指纹=SHA1(明文)，全部实证吻合）。
   明文 = `{certificate(CN=ARAD internal desktop, P-256, CA+client/server EKU), control, gm, launcher, server 四个 16 字节 token}`。
5. **HTTP 门面已探明但未开**：`/api/v1/session`、`/api/v1/ui/presence`、`X-ARAD-Desktop-Role`、
   GUI 内明文路由 `/api/v1/actions/{start-server,start-game,start-client,stop-game,shutdown}`（163 个端点）。
   token 直接放 Authorization/Cookie/?key=/X-ARAD-Desktop-Token 一律 403「原生界面会话无效」→
   握手需要确切格式（候选 env：`ARAD_LOCAL_CONTROL_KEY/ARAD_SECURE_CAPABILITY/ARAD_GM_TOKEN_FILE`；
   下一步用 SSLKEYLOGFILE+抓包定形）。
6. **GUI（1.7.6 NativeAOT）在 stock wine 11.21 立即死亡**：
   `unimplemented function ntdll.dll.NtCreateWaitCompletionPacket`——与冻结的 route-3 结论一致，
   升级 NativeAOT 没有绕开这道门（`smoke-176/gui.log`）。
7. **两个游戏服组件本身在 Wine 下可执行**：
   `arad-login.exe --help` / `arad-game.exe --help` 正常；login 实跑到「licensed secure
   backend capability is unavailable」——即它们要求控制程序签发的 capability
   （`-game-admin 127.0.0.1:17681` 内部 TLS），佐证「控制程序是唯一正规入口」。
   `-print-client-arg` 支持向 ARAD.exe 直接下发 opaque account/token。
8. `-start-server` 无头直启失败点：`等待选择客户端目录`（launcher.json `client_dir` 需指向存在的
   客户端目录；缺目录时也不启动服务）。

## 未完成 / 风险项

- desktopauth 确切握手（头名/签名/challenge 流）——用 keylog+pcap 一锤定音。
- ARAD.exe（32 位）在 Wine 下从未实测（本冒烟未起客户端）。
- MOD 装配（prepared MOD plan，`ARAD_CLIENT_MOD_PLAN_PATH`）默认走控制程序 API。

## 复现

```bash
S=.analysis/smoke-176
export WINEPREFIX=$S/pfx
cd $S/pfx/drive_c/dnf/启动器 && wine64 arad-control.exe -native=false
python3 tools/wine_dpapi_decrypt.py $S/pfx/drive_c/dnf/数据库/state/launcher/native-control.json
```
