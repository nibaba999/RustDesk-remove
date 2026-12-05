#!/usr/bin/env bash
# Jakarta Desk 中继服务器一键安装脚本
#
# 在一台 Linux 云服务器上安装 RustDesk 中继服务 (hbbr)，开机自启，
# 并放行防火墙端口。装好后，把脚本最后打印的“地址”填到手机 App：
#   设置 → 中继服务器 → 添加自己的服务器
#
# 用法（root 运行）：
#   bash install-relay.sh              安装或更新
#   bash install-relay.sh status       查看运行状态
#   bash install-relay.sh uninstall    卸载
#
# 可选环境变量：
#   PORT=21117     中继端口（改了的话，App 里地址要写成 IP:端口）
#   ZIP=/root/rustdesk-server-linux-amd64.zip
#                  服务器下载不了 GitHub 时，先把安装包传到服务器，再用它安装
#   VERSION=1.1.16 RustDesk Server 版本

set -euo pipefail

VERSION="${VERSION:-1.1.16}"
PORT="${PORT:-21117}"
ZIP="${ZIP:-}"
# Jakarta Desk 客户端内置的公钥：中继只接受带这把钥匙的连接，
# 别人的 RustDesk 客户端用不了你的中继。不要改。
KEY="${KEY:-Oozfe3lNU3bSETwvwruxSqQVs5jjzE50ZlKRZcNjx+4=}"

DIR=/opt/jakarta-relay
UNIT=/etc/systemd/system/jakarta-relay.service

say() { printf '\033[1;32m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[注意]\033[0m %s\n' "$*"; }
die() { printf '\033[1;31m[失败]\033[0m %s\n' "$*" >&2; exit 1; }

[ "$(id -u)" = 0 ] || die "请用 root 运行：sudo bash $0"
command -v systemctl >/dev/null || die "这台服务器没有 systemd，脚本不支持（请换 Ubuntu / Debian / CentOS 等常见系统）"

public_ip() {
  local ip=""
  for u in https://ip.3322.net https://api.ipify.org https://ifconfig.me; do
    ip=$(curl -s4 --max-time 5 "$u" 2>/dev/null | tr -d '[:space:]') || true
    if [[ "$ip" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
      echo "$ip"
      return
    fi
  done
  echo "（自动获取失败，请到云服务器控制台查看“公网 IP”）"
}

status() {
  systemctl --no-pager status jakarta-relay | head -n 12 || true
  echo
  if command -v ss >/dev/null; then
    ss -ltn | grep -E ":${PORT}\b" >/dev/null && say "端口 ${PORT} 正在监听" || warn "端口 ${PORT} 没有在监听"
  fi
}

uninstall() {
  systemctl disable --now jakarta-relay 2>/dev/null || true
  rm -f "$UNIT"
  systemctl daemon-reload
  rm -rf "$DIR"
  say "已卸载。云服务器安全组里放行的端口请自行删除。"
}

case "${1:-install}" in
  status) status; exit 0 ;;
  uninstall) uninstall; exit 0 ;;
  install) ;;
  *) die "未知参数：$1（可用：install / status / uninstall）" ;;
esac

case "$(uname -m)" in
  x86_64 | amd64) ARCH=amd64 ;;
  aarch64 | arm64) ARCH=arm64v8 ;;
  armv7l) ARCH=armv7 ;;
  i386 | i686) ARCH=i386 ;;
  *) die "不支持的 CPU 架构：$(uname -m)" ;;
esac

install_pkgs() {
  local missing=()
  for p in "$@"; do command -v "$p" >/dev/null || missing+=("$p"); done
  [ ${#missing[@]} -eq 0 ] && return
  say "安装依赖：${missing[*]}"
  if command -v apt-get >/dev/null; then
    apt-get update -qq && apt-get install -y -qq "${missing[@]}"
  elif command -v dnf >/dev/null; then
    dnf install -y -q "${missing[@]}"
  elif command -v yum >/dev/null; then
    yum install -y -q "${missing[@]}"
  else
    die "请先手动安装：${missing[*]}"
  fi
}
install_pkgs curl unzip

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

NAME="rustdesk-server-linux-${ARCH}.zip"
if [ -n "$ZIP" ]; then
  [ -f "$ZIP" ] || die "找不到文件：$ZIP"
  cp "$ZIP" "$TMP/server.zip"
else
  URL="https://github.com/rustdesk/rustdesk-server/releases/download/${VERSION}/${NAME}"
  say "下载 ${NAME}（RustDesk Server ${VERSION}）"
  if ! curl -fL --retry 3 --connect-timeout 15 -o "$TMP/server.zip" "$URL"; then
    echo
    warn "从 GitHub 下载失败（国内服务器常见）。请这样做："
    echo "  1. 在能上 GitHub 的电脑上下载：$URL"
    echo "  2. 把文件上传到服务器，比如放在 /root/${NAME}"
    echo "  3. 重新运行：ZIP=/root/${NAME} bash $0"
    exit 1
  fi
fi

unzip -tq "$TMP/server.zip" >/dev/null || die "安装包损坏，请重新下载"
mkdir -p "$DIR"
unzip -o -j -q "$TMP/server.zip" "${ARCH}/hbbr" -d "$TMP" || die "安装包里没有 ${ARCH}/hbbr，请确认下载的是 ${NAME}"
systemctl stop jakarta-relay 2>/dev/null || true
install -m 755 "$TMP/hbbr" "$DIR/hbbr"

say "配置开机自启服务 jakarta-relay"
cat >"$UNIT" <<EOF
[Unit]
Description=Jakarta Desk relay server (RustDesk hbbr)
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
WorkingDirectory=${DIR}
ExecStart=${DIR}/hbbr -p ${PORT} -k ${KEY}
Restart=always
RestartSec=3
LimitNOFILE=1048576

[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable --now jakarta-relay >/dev/null

# 服务器自带防火墙放行端口（云厂商的“安全组”需要在网页控制台另外放行）
if command -v ufw >/dev/null && ufw status 2>/dev/null | grep -q "Status: active"; then
  ufw allow "${PORT}/tcp" >/dev/null && say "ufw 已放行 TCP ${PORT}"
fi
if command -v firewall-cmd >/dev/null && firewall-cmd --state >/dev/null 2>&1; then
  firewall-cmd --permanent --add-port="${PORT}/tcp" >/dev/null && firewall-cmd --reload >/dev/null && say "firewalld 已放行 TCP ${PORT}"
fi

sleep 2
systemctl is-active --quiet jakarta-relay || {
  journalctl -u jakarta-relay -n 20 --no-pager || true
  die "中继服务没有启动成功，上面是日志"
}

IP=$(public_ip)
if [ "$PORT" = 21117 ]; then ADDR="$IP"; else ADDR="${IP}:${PORT}"; fi

cat <<EOF

========================================================
  中继服务器已安装并启动
--------------------------------------------------------
  请在手机 App 里填写（设置 → 中继服务器 → 添加自己的服务器）：
    名称：随便起，比如“上海”
    地址：${ADDR}
    所在地区：服务器在中国大陆选“国内”，否则选“海外”
--------------------------------------------------------
  还差一步：到云服务器控制台的“安全组 / 防火墙”里
  放行 入方向 TCP ${PORT}，来源 0.0.0.0/0
--------------------------------------------------------
  查看状态：bash $0 status
  查看日志：journalctl -u jakarta-relay -f
  卸载：    bash $0 uninstall
========================================================
EOF
