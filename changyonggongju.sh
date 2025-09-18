#!/bin/bash
# Ubuntu / Debian 常用工具自动安装脚本（无防火墙 + Speedtest）
# 加入 apt update，去掉 ping 检测，保证通用性

set -e  # 出错立即退出
trap 'echo "❌ 脚本执行失败，请检查网络或软件源配置"' ERR

# 常用工具列表
TOOLS=(
    apt-transport-https
    ca-certificates
    curl
    wget
    git
    vim
    nano
    htop
    unzip
    zip
    tar
    gzip
    bzip2
    xz-utils
    net-tools
    dnsutils
    lsof
    tree
    jq
)

# 检查 root 权限
if [ "$EUID" -ne 0 ]; then
    echo "请用 root 权限运行此脚本（sudo bash $0）"
    exit 1
fi

# 检测系统类型
if [ -f /etc/os-release ]; then
    . /etc/os-release
    OS=$ID
else
    echo "无法检测系统类型"
    exit 1
fi
echo "检测到系统: $OS"

# 更新软件源（加上 apt update）
echo "📡 更新软件源..."
apt update -y --allow-releaseinfo-change

# 再执行一次 apt update，确保最新
apt update -y

# 一次性安装缺失的常用工具
MISSING_PKGS=()
for pkg in "${TOOLS[@]}"; do
    dpkg -s "$pkg" &>/dev/null || MISSING_PKGS+=("$pkg")
done
if [ ${#MISSING_PKGS[@]} -gt 0 ]; then
    echo "📦 正在安装: ${MISSING_PKGS[*]}"
    apt install -y "${MISSING_PKGS[@]}"
else
    echo "✅ 常用工具已全部安装"
fi

# 安装 Speedtest（Ookla 官方版本）
if command -v speedtest &>/dev/null; then
    echo "✅ 已安装: speedtest"
else
    echo "📡 安装 Ookla Speedtest..."
    command -v curl &>/dev/null || apt install -y curl
    curl -s https://packagecloud.io/install/repositories/ookla/speedtest-cli/script.deb.sh | bash
    apt install -y speedtest
fi

echo "🎯 所有工具已安装完成！"