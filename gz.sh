#!/bin/bash

# VPS Mount Manager Script
# 文件名: vps_mount_manager.sh
# 描述: 通过 SSHFS 挂载和管理远程 VPS 服务器，支持 Telegram 通知

SCRIPT_NAME="vps_mount_manager.sh"
CONFIG_FILE="$HOME/.vps_mount_aliases"
TELEGRAM_CONFIG="$HOME/.vps_mount_telegram"
LOG_FILE="/var/log/vps-mount-manager.log"
MOUNT_BASE="/root"

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
PURPLE='\033[0;35m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

# 符号定义
SUCCESS="✅"
FAILURE="❌"
WARNING="⚠️"
INFO="ℹ️"
TELEGRAM="📡"

# 检查 root 权限
check_root() {
    if [[ $EUID -ne 0 ]]; then
        echo -e "${FAILURE} ${RED}错误: 此脚本必须以 root 权限运行${NC}"
        echo -e "${INFO} 请使用: sudo ./$SCRIPT_NAME"
        exit 1
    fi
}

# 日志记录函数
log_action() {
    local message="$1"
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    echo "[$timestamp] $message" >> "$LOG_FILE"
    echo -e "${INFO} ${BLUE}日志: $message${NC}"
}

# 显示带颜色的消息
show_message() {
    local type="$1"
    local message="$2"
    
    case $type in
        "success") echo -e "${SUCCESS} ${GREEN}$message${NC}" ;;
        "error") echo -e "${FAILURE} ${RED}$message${NC}" ;;
        "warning") echo -e "${WARNING} ${YELLOW}$message${NC}" ;;
        "info") echo -e "${INFO} ${BLUE}$message${NC}" ;;
        "telegram") echo -e "${TELEGRAM} ${PURPLE}$message${NC}" ;;
    esac
}

# 安全输入函数（处理 Interrupted system call）
safe_read() {
    local prompt="$1"
    local variable="$2"
    local is_password="${3:-false}"
    
    while true; do
        if [[ "$is_password" == "true" ]]; then
            read -s -p "$prompt" "$variable"
            echo
        else
            read -p "$prompt" "$variable"
        fi
        
        if [[ $? -eq 0 ]]; then
            if [[ -n "${!variable}" ]]; then
                break
            else
                show_message "warning" "输入不能为空，请重新输入"
            fi
        else
            show_message "warning" "输入中断，请重新输入"
        fi
    done
}

# 检查依赖工具
check_dependencies() {
    local missing_tools=()
    
    if ! command -v sshfs &> /dev/null; then
        missing_tools+=("sshfs")
    fi
    
    if ! command -v sshpass &> /dev/null; then
        missing_tools+=("sshpass")
    fi
    
    if ! command -v curl &> /dev/null; then
        missing_tools+=("curl")
    fi
    
    if [[ ${#missing_tools[@]} -gt 0 ]]; then
        show_message "warning" "缺少必要的工具: ${missing_tools[*]}"
        echo "安装命令:"
        if command -v apt &> /dev/null; then
            echo "  apt update && apt install -y ${missing_tools[*]}"
        elif command -v yum &> /dev/null; then
            echo "  yum install -y ${missing_tools[*]}"
        elif command -v dnf &> /dev/null; then
            echo "  dnf install -y ${missing_tools[*]}"
        else
            echo "  请根据您的系统包管理器安装: ${missing_tools[*]}"
        fi
        echo
        return 1
    fi
    return 0
}

# 初始化配置文件
init_config() {
    if [[ ! -f "$CONFIG_FILE" ]]; then
        touch "$CONFIG_FILE"
        chmod 600 "$CONFIG_FILE"
        show_message "info" "创建配置文件: $CONFIG_FILE"
    else
        chmod 600 "$CONFIG_FILE" 2>/dev/null || true
    fi
    
    if [[ ! -f "$TELEGRAM_CONFIG" ]]; then
        touch "$TELEGRAM_CONFIG"
        chmod 600 "$TELEGRAM_CONFIG"
        show_message "info" "创建 Telegram 配置文件: $TELEGRAM_CONFIG"
    else
        chmod 600 "$TELEGRAM_CONFIG" 2>/dev/null || true
    fi
}

# 配置 Telegram 通知
configure_telegram() {
    show_message "telegram" "配置 Telegram 通知功能"
    
    local chat_id=""
    local bot_token=""
    
    # 检查是否已配置
    if [[ -f "$TELEGRAM_CONFIG" ]] && [[ -s "$TELEGRAM_CONFIG" ]]; then
        source "$TELEGRAM_CONFIG"
        if [[ -n "$TELEGRAM_CHAT_ID" ]] && [[ -n "$TELEGRAM_BOT_TOKEN" ]]; then
            show_message "info" "当前已配置 Telegram 通知"
            safe_read "是否重新配置? (y/n): " reconfigure
            if [[ ! "$reconfigure" =~ ^[Yy]$ ]]; then
                return 0
            fi
        fi
    fi
    
    echo
    show_message "info" "Telegram 配置说明:"
    echo "1. 在 Telegram 中创建机器人: 搜索 @BotFather，发送 /newbot 命令"
    echo "2. 获取机器人 Token"
    echo "3. 获取 Chat ID: 向机器人发送消息，然后访问 https://api.telegram.org/bot<YourBOTToken>/getUpdates"
    echo
    
    safe_read "请输入 Telegram Chat ID: " chat_id
    safe_read "请输入 Telegram Bot Token: " bot_token true
    
    # 验证配置
    if [[ -z "$chat_id" ]] || [[ -z "$bot_token" ]]; then
        show_message "error" "Chat ID 和 Token 不能为空"
        return 1
    fi
    
    # 测试配置
    show_message "info" "测试 Telegram 配置..."
    if send_telegram_message "🔔 VPS Mount Manager 测试通知\n\n✅ Telegram 通知配置成功！\n🕐 时间: $(date '+%Y-%m-%d %H:%M:%S')" "$chat_id" "$bot_token"; then
        show_message "success" "Telegram 配置测试成功"
    else
        show_message "error" "Telegram 配置测试失败，请检查 Chat ID 和 Token"
        safe_read "是否继续保存配置? (y/n): " save_anyway
        if [[ ! "$save_anyway" =~ ^[Yy]$ ]]; then
            return 1
        fi
    fi
    
    # 保存配置
    cat > "$TELEGRAM_CONFIG" << EOF
TELEGRAM_CHAT_ID="$chat_id"
TELEGRAM_BOT_TOKEN="$bot_token"
