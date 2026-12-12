# wine-env 容器镜像

把**已验证的 Wine 环境**整体打包，免去 Deck/发行版之间 Wine 版本差异的排查。
基础是 Fedora 官方 wine 包（Fedora 的 wine 即 Staging 构建）。

## 构建

```bash
podman build -t dnf90jp-wine-env:latest container/
```

发布（本仓库 Release `wine-env-11.23`，约 1.1GB）：

```bash
podman save dnf90jp-wine-env:latest | zstd -T0 -8 -o dnf90jp-wine-env-11.23.tar.zst
```

## 使用（Deck）

```bash
zstd -d dnf90jp-wine-env-11.23.tar.zst -c | podman load
ARAD_CONTAINER=podman bash tools/web/arad-web.sh up
```

## 容器模式要点（都是实测踩出来的）

| 要点 | 原因 |
|---|---|
| `LANG/LC_ALL=C.UTF-8`（镜像内置） | 否则 wine 处理中文路径（`启动器/web`）乱码，ARADServer 起不来 |
| `-e USER=$USER -e HOME=/home/$USER` | wine 用户目录取 $HOME/$USER，统一为宿主用户名，路径约定 `C:\Users\<用户名>\...` 与本地 Wine 一致 |
| 管理页 URL 用 `WINEDEBUG=+exec` 日志捕获 | ARADServer 通过 ShellExecute 开浏览器；容器里 wine 的 `http` 协议关联走 DDE 分支失败（"Nothing appropriate found"），shim 收不到。`+exec` 日志里有原始 `file=L"http://127.0.0.1:<port>/#<token>"`，包装脚本轮询提取后在宿主 `xdg-open` |
| `--device /dev/dri`（+ 有则 `/dev/ntsync`） | wined3d GL 渲染；ntsync 是 wine 11 的同步加速 |
| `--network=host` | 服务端绑定 127.0.0.1 随机端口，宿主浏览器直连 |

镜像内 `/usr/local/{bin,sbin}/xdg-open` 是写 URL 到共享文件的 shim（备用通路，
当前 wine 11.23 在容器内走不到它，保留无害）。
