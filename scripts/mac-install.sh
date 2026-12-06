#!/bin/bash
# Jakarta Desk 一键安装 / 更新（macOS，Apple 芯片）：下载最新版、替换旧程序、
# 清掉旧权限，再一步步带你重新授权屏幕录制和辅助功能。
#   curl -fsSL https://raw.githubusercontent.com/nibaba999/RustDesk-remove/main/scripts/mac-install.sh | bash
# 指定版本：... | bash -s v1.4.9-j20
# 只下载和检查、不安装：... | JK_DRY=1 bash
set -e
REPO=nibaba999/RustDesk-remove
APP=/Applications/RustDesk.app
BUNDLE=com.carriez.rustdesk
TAG="$1"

say() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
die() { printf '\033[1;31m错误：\033[0m%s\n' "$*"; exit 1; }

[ "$(uname -s)" = Darwin ] || die "这个脚本只能在 Mac 上运行"
[ "$(uname -m)" = arm64 ] || die "目前只有 Apple 芯片（M 系列）的安装包"

say "查找安装包…"
if [ -n "$TAG" ]; then
  API="https://api.github.com/repos/$REPO/releases/tags/$TAG"
else
  API="https://api.github.com/repos/$REPO/releases?per_page=40"
fi
URL=$(curl -fsSL "$API" | grep -o '"browser_download_url": *"[^"]*\.dmg"' | head -1 | sed 's/.*"\(https[^"]*\)"$/\1/') || true
[ -n "$URL" ] || die "没找到 Mac 安装包（网络不通，或 GitHub 访问次数超限，过一会儿再试）"
VER=$(echo "$URL" | sed 's#.*/download/\([^/]*\)/.*#\1#')
say "版本：$VER"

TMP=$(mktemp -d)
MNT=""
cleanup() { [ -n "$MNT" ] && hdiutil detach "$MNT" -quiet 2>/dev/null; rm -rf "$TMP"; }
trap cleanup EXIT

say "下载中…"
curl -fL --retry 3 --progress-bar -o "$TMP/jk.dmg" "$URL" || die "下载失败"

MNT=$(hdiutil attach -nobrowse -readonly -noautoopen "$TMP/jk.dmg" 2>/dev/null | grep -o '/Volumes/.*' | head -1)
SRC=$(find "$MNT" -maxdepth 1 -name '*.app' | head -1)
[ -n "$SRC" ] || die "安装包里没有找到程序"
codesign --verify --deep "$SRC" 2>/dev/null || die "安装包签名校验失败，可能下载不完整，请重试"

if [ -n "$JK_DRY" ]; then
  say "检查通过（JK_DRY 模式，没有安装）：$SRC"
  exit 0
fi

say "关闭正在运行的 RustDesk…"
osascript -e 'quit app "RustDesk"' >/dev/null 2>&1 || true
sleep 1
pkill -x RustDesk 2>/dev/null || true

say "安装到 $APP（如提示输入密码，是 Mac 的开机密码）…"
if [ -e "$APP" ]; then
  rm -rf "$APP" 2>/dev/null || sudo rm -rf "$APP"
fi
ditto "$SRC" "$APP" 2>/dev/null || sudo ditto "$SRC" "$APP"
xattr -cr "$APP" 2>/dev/null || sudo xattr -cr "$APP"

# 每个新版本的签名都不同，旧的权限记录对不上新程序，会导致一直要求授权。
say "清除旧的权限记录（屏幕录制、辅助功能）…"
tccutil reset ScreenCapture "$BUNDLE" >/dev/null 2>&1 || true
tccutil reset Accessibility "$BUNDLE" >/dev/null 2>&1 || true

# 等用户按回车（用 curl | bash 运行时也能读到键盘）
pause() { printf '\n\033[1;33m%s\033[0m' "$1"; read -r _ </dev/tty || true; }
pane() { open "x-apple.systempreferences:com.apple.preference.security?$1" 2>/dev/null || open -b com.apple.systempreferences; }

say "打开 RustDesk（它会出现在权限列表里）…"
open "$APP"
sleep 3

say "第 1 步：屏幕录制权限"
pane Privacy_ScreenCapture
echo "   在刚打开的「屏幕与系统录音」里，把 RustDesk 的开关打开。"
echo "   列表里没有的话，点 + 号，选「应用程序 → RustDesk」。"
echo "   如果系统提示「退出并重新打开」，选「稍后」。"
pause "做完后按回车继续…"

say "第 2 步：辅助功能权限（键盘鼠标控制要用）"
pane Privacy_Accessibility
echo "   在「辅助功能」里，把 RustDesk 的开关打开（没有就点 + 号添加）。"
pause "做完后按回车继续…"

say "重启 RustDesk，让权限生效…"
osascript -e 'quit app "RustDesk"' >/dev/null 2>&1 || true
sleep 2
pkill -x RustDesk 2>/dev/null || true
sleep 1
open "$APP"

printf '\n\033[1;32m全部完成：%s 已安装，权限已授予。\033[0m\n' "$VER"
echo "以后更新版本，再运行一次同样的命令就行。"
