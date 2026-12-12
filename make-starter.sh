# 组装可运行环境（从上游两个 zip，不打包任何游戏二进制）
# 用法: ./make-starter.sh <服务端-网页登录版.zip> <完整客户端.zip> [prefix路径]
# 默认 prefix: ~/.wine-90jp
set -euo pipefail

SERVER_ZIP=${1:?用法: make-starter.sh <服务端-网页登录版.zip> <完整客户端.zip> [prefix]}
CLIENT_ZIP=${2:?缺少完整客户端 zip}
PREFIX=${3:-$HOME/.wine-90jp}
CONTAINER=${ARAD_CONTAINER:-}
IMAGE=${ARAD_IMAGE:-localhost/dnf90jp-wine-env:latest}
WINE=${WINE_CMD:-wine64}

for z in "$SERVER_ZIP" "$CLIENT_ZIP"; do
  [ -f "$z" ] || { echo "找不到 $z"; exit 1; }
done
command -v unzip >/dev/null || true
exzip(){ python3 - "$1" "$2" <<'EOF'
import zipfile,sys
z=zipfile.ZipFile(sys.argv[1]); z.extractall(sys.argv[2]); print(f"  解压 {len(z.namelist())} 项")
EOF
}

if [ -n "$CONTAINER" ]; then
  boot_prefix(){ podman run --rm -e WINEPREFIX="$PREFIX" -e WINEDEBUG=-all \
      -e USER="${USER:-$(id -un)}" -e HOME="$HOME" \
      -v "$HOME:$HOME" "$IMAGE" wine wineboot >/dev/null 2>&1; }
elif [ "$WINE" = wine64 ] && ! command -v wine64 >/dev/null; then
  WINE="flatpak run --command=wine org.winehq.Wine"
  boot_prefix(){ $WINE wineboot >/dev/null 2>&1; }
else
  boot_prefix(){ WINEPREFIX="$PREFIX" $WINE wineboot >/dev/null 2>&1; }
fi

echo "[1/4] 初始化 Wine prefix: $PREFIX"
mkdir -p "$PREFIX"
export WINEPREFIX="$PREFIX" WINEDEBUG=-all
if [ ! -d "$PREFIX/drive_c/windows" ]; then
  boot_prefix || true
  [ -d "$PREFIX/drive_c/windows/syswow64" ] || { echo "prefix 初始化失败"; exit 1; }
fi

echo "[2/4] 部署服务端 → drive_c/webver/ （约 1 分钟）"
mkdir -p "$PREFIX/drive_c/webver"
exzip "$SERVER_ZIP" "$PREFIX/drive_c/webver"
[ -f "$PREFIX/drive_c/webver/AradServer/启动器/web/ARADServer.exe" ] || {
  echo "服务端 zip 结构不对（应含 AradServer/启动器/web/ARADServer.exe）"; exit 1; }

echo "[3/4] 部署客户端 → drive_c/users/$(whoami)/Desktop/Games/dnf-90jp/ （约 19GB，需要几分钟）"
CLIENT_DIR="$PREFIX/drive_c/users/$(whoami)/Desktop/Games/dnf-90jp"
mkdir -p "$CLIENT_DIR"
exzip "$CLIENT_ZIP" "$CLIENT_DIR"
[ -f "$CLIENT_DIR/DNF_JP_90_Full/ARAD.exe" ] || {
  echo "客户端 zip 结构不对（应含 DNF_JP_90_Full/ARAD.exe）"; exit 1; }

echo "[4/4] 完成。启动："
cat <<EOF

  bash tools/web/arad-web.sh up

  首次使用（浏览器页面内）：
    1. 逐字输入授权确认文字
    2. 客户端目录选择: C:\\Users\\$(whoami)\\Desktop\\Games\\dnf-90jp\\DNF_JP_90_Full
    3. 初始化 MOD → 启动服务 → 游戏自动启动
    4. 建议桌面模式建一次角色（创建面板需要真实键鼠输入）

  备份 = 拷走 $PREFIX/drive_c/webver/AradServer/数据库/

EOF
