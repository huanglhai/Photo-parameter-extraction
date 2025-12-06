#!/bin/bash
# -*- coding: utf-8 -*-
# 图片信息提取工具服务管理脚本
# 用于启动、停止、重启和查看服务状态

set -e

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# 应用配置
APP_DIR="/home/ubuntu/image-extractor"
VENV_DIR="$APP_DIR/image_extractor_env"
SERVICE_NAME="image-extractor"
PID_FILE="$APP_DIR/app.pid"
LOG_FILE="$APP_DIR/logs/service.log"

# 日志函数
log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

log_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# 检查应用目录
check_app_dir() {
    if [[ ! -d "$APP_DIR" ]]; then
        log_error "应用目录不存在: $APP_DIR"
        exit 1
    fi
    
    if [[ ! -d "$VENV_DIR" ]]; then
        log_error "虚拟环境不存在: $VENV_DIR"
        exit 1
    fi
    
    if [[ ! -f "$APP_DIR/app.py" ]]; then
        log_error "主应用文件不存在: $APP_DIR/app.py"
        exit 1
    fi
}

# 创建日志目录
ensure_log_dir() {
    mkdir -p "$APP_DIR/logs"
}

# 检查服务是否运行
is_service_running() {
    # 检查systemd服务
    if systemctl is-active --quiet "$SERVICE_NAME" 2>/dev/null; then
        return 0
    fi
    
    # 检查手动启动的进程
    local pids=$(pgrep -f "python.*app.py" 2>/dev/null || true)
    if [[ -n "$pids" ]]; then
        return 0
    fi
    
    return 1
}

# 检查端口是否监听
is_port_listening() {
    if netstat -tlnp 2>/dev/null | grep -q ":5000 "; then
        return 0
    else
        return 1
    fi
}

# 手动启动服务
start_service_manual() {
    log_info "手动启动服务..."
    
    # 切换到应用目录
    cd "$APP_DIR"
    
    # 激活虚拟环境
    if [[ ! -d "$VENV_DIR" ]]; then
        log_error "虚拟环境不存在: $VENV_DIR"
        return 1
    fi
    
    source "$VENV_DIR/bin/activate"
    
    # 检查Python和依赖
    if ! python -c "import Flask, PIL, requests" 2>/dev/null; then
        log_error "Python依赖检查失败"
        return 1
    fi
    
    # 检查环境变量文件
    if [[ ! -f "$APP_DIR/.env" ]]; then
        log_warning "环境变量文件不存在，使用默认配置"
    fi
    
    # 设置环境变量
    export FLASK_APP=app.py
    export FLASK_ENV=production
    export HOST=0.0.0.0
    export PORT=5000
    
    # 启动应用（后台运行）
    log_info "启动Flask应用..."
    nohup python app.py > "$APP_DIR/logs/app.log" 2>&1 &
    local pid=$!
    
    # 保存PID
    echo $pid > "$PID_FILE"
    
    log_success "应用启动成功，PID: $pid"
    
    # 等待应用启动
    sleep 2
    
    # 检查进程是否仍在运行
    if kill -0 $pid 2>/dev/null; then
        log_success "应用进程运行正常"
    else
        log_error "应用进程启动失败"
        return 1
    fi
}

# 启动服务
start_service() {
    log_info "启动图片信息提取服务..."
    
    # 检查是否已经运行
    if is_service_running; then
        log_warning "服务已经在运行中"
        return 0
    fi
    
    # 确保日志目录存在
    ensure_log_dir
    
    # 检查当前用户和权限
    local current_user=$(whoami)
    log_info "当前用户: $current_user"
    
    # 如果是root用户，尝试使用systemd
    if [[ "$current_user" == "root" ]]; then
        log_info "检测到root用户，尝试使用systemd启动服务..."
        if systemctl start "$SERVICE_NAME" 2>/dev/null; then
            log_success "systemd服务启动成功"
        else
            log_warning "systemd启动失败，尝试手动启动..."
            start_service_manual
        fi
    else
        log_info "使用手动方式启动服务..."
        start_service_manual
    fi
    
    # 等待服务启动
    sleep 3
    
    # 检查服务状态
    if is_service_running; then
        log_success "服务运行正常"
        
        # 检查端口
        if is_port_listening; then
            log_success "端口5000正在监听"
        else
            log_warning "端口5000未监听，请检查配置"
        fi
    else
        log_error "服务启动失败"
        show_service_status
        return 1
    fi
}

# 停止服务
stop_service() {
    log_info "停止图片信息提取服务..."
    
    # 检查服务是否运行
    if ! is_service_running; then
        log_warning "服务未运行"
        return 0
    fi
    
    local stopped=false
    
    # 尝试停止systemd服务
    if systemctl is-active --quiet "$SERVICE_NAME" 2>/dev/null; then
        if systemctl stop "$SERVICE_NAME" 2>/dev/null; then
            log_success "systemd服务停止成功"
            stopped=true
        fi
    fi
    
    # 停止手动启动的进程
    local pids=$(pgrep -f "python.*app.py" 2>/dev/null || true)
    if [[ -n "$pids" ]]; then
        for pid in $pids; do
            if kill -0 $pid 2>/dev/null; then
                kill $pid 2>/dev/null || true
                log_success "已停止进程 $pid"
                stopped=true
            fi
        done
        
        # 等待进程停止
        sleep 2
        
        # 强制杀死仍在运行的进程
        pids=$(pgrep -f "python.*app.py" 2>/dev/null || true)
        if [[ -n "$pids" ]]; then
            for pid in $pids; do
                kill -9 $pid 2>/dev/null || true
                log_warning "强制停止进程 $pid"
            done
        fi
    fi
    
    if [[ "$stopped" == "true" ]]; then
        log_success "服务停止成功"
        
        # 等待服务停止
        sleep 2
        
        # 检查服务状态
        if ! is_service_running; then
            log_success "服务已停止"
        else
            log_error "服务停止失败"
            return 1
        fi
    else
        log_error "服务停止失败"
        return 1
    fi
}

# 重启服务
restart_service() {
    log_info "重启图片信息提取服务..."
    
    # 先停止服务
    stop_service
    
    # 等待一下
    sleep 2
    
    # 启动服务
    start_service
    
    # 等待服务启动
    sleep 3
    
    # 检查服务状态
    if is_service_running; then
        log_success "服务运行正常"
        
        # 检查端口
        if is_port_listening; then
            log_success "端口5000正在监听"
        else
            log_warning "端口5000未监听，请检查配置"
        fi
    else
        log_error "服务重启失败"
        show_service_status
        return 1
    fi
}

# 显示服务状态
show_service_status() {
    log_info "查看服务状态..."
    
    echo
    echo "=================================="
    echo "服务状态信息"
    echo "=================================="
    
    # systemd服务状态
    echo "SystemD服务状态:"
    if systemctl is-active --quiet "$SERVICE_NAME" 2>/dev/null; then
        echo "  状态: 运行中 ✓"
    else
        echo "  状态: 已停止 ✗"
    fi
    
    if systemctl is-enabled --quiet "$SERVICE_NAME" 2>/dev/null; then
        echo "  开机启动: 已启用 ✓"
    else
        echo "  开机启动: 未启用 ✗"
    fi
    
    # 端口状态
    echo
    echo "端口状态:"
    if is_port_listening; then
        echo "  5000端口: 正在监听 ✓"
        # 显示监听进程
        local pid=$(netstat -tlnp 2>/dev/null | grep ":5000 " | awk '{print $7}' | cut -d'/' -f1)
        if [[ -n "$pid" ]]; then
            echo "  进程ID: $pid"
        fi
    else
        echo "  5000端口: 未监听 ✗"
    fi
    
    # 进程信息
    echo
    echo "进程信息:"
    local pids=$(pgrep -f "python.*app.py" 2>/dev/null || true)
    if [[ -n "$pids" ]]; then
        echo "  Python进程: $pids"
        for pid in $pids; do
            echo "    PID $pid: $(ps -p $pid -o comm,etime,pcpu,pmem --no-headers 2>/dev/null || echo '无法获取信息')"
        done
    else
        echo "  Python进程: 未找到"
    fi
    
    # 资源使用情况
    echo
    echo "资源使用:"
    echo "  内存使用: $(free -h | awk 'NR==2{printf "%.1f%% (%s/%s)", $3*100/$2, $3, $2}')"
    echo "  磁盘使用: $(df -h "$APP_DIR" | awk 'NR==2{printf "%s (%s)", $5, $4}')"
    
    # 最近的日志
    echo
    echo "最近日志 (最近5行):"
    if [[ -f "$APP_DIR/logs/app.log" ]]; then
        tail -5 "$APP_DIR/logs/app.log" | sed 's/^/    /'
    else
        echo "    日志文件不存在"
    fi
    
    echo "=================================="
}

# 显示日志
show_logs() {
    local lines=${1:-50}
    local follow=${2:-false}
    
    log_info "显示服务日志 (最近 $lines 行)..."
    
    if [[ -f "$APP_DIR/logs/app.log" ]]; then
        echo
        echo "=================================="
        echo "应用日志"
        echo "=================================="
        
        if [[ "$follow" == "true" ]]; then
            tail -f "$APP_DIR/logs/app.log"
        else
            tail -n "$lines" "$APP_DIR/logs/app.log"
        fi
    else
        log_warning "应用日志文件不存在: $APP_DIR/logs/app.log"
    fi
    
    # 显示错误日志
    if [[ -f "$APP_DIR/logs/error.log" ]]; then
        echo
        echo "=================================="
        echo "错误日志"
        echo "=================================="
        tail -n "$lines" "$APP_DIR/logs/error.log"
    fi
    
    # 显示系统日志
    echo
    echo "=================================="
    echo "系统日志 (SystemD)"
    echo "=================================="
    
    if [[ "$follow" == "true" ]]; then
        sudo journalctl -u "$SERVICE_NAME" -f 2>/dev/null || echo "无法获取系统日志"
    else
        sudo journalctl -u "$SERVICE_NAME" -n "$lines" 2>/dev/null || echo "无法获取系统日志"
    fi
}

# 测试API
test_api() {
    log_info "测试API接口..."
    
    # 检查服务是否运行
    if ! is_service_running; then
        log_error "服务未运行，无法测试API"
        return 1
    fi
    
    echo
    echo "=================================="
    echo "API测试结果"
    echo "=================================="
    
    # 测试健康检查
    echo "1. 测试健康检查接口..."
    if curl -s -f "http://localhost:5000/health" | python3 -m json.tool 2>/dev/null; then
        echo "   ✓ 健康检查通过"
    else
        echo "   ✗ 健康检查失败"
    fi
    
    echo
    
    # 测试API信息
    echo "2. 测试API信息接口..."
    if curl -s -f "http://localhost:5000/info" | python3 -m json.tool 2>/dev/null; then
        echo "   ✓ API信息获取成功"
    else
        echo "   ✗ API信息获取失败"
    fi
    
    echo
    echo "=================================="
    log_success "API测试完成"
}

# 性能监控
performance_monitor() {
    log_info "性能监控..."
    
    echo
    echo "=================================="
    echo "性能监控信息"
    echo "=================================="
    
    # CPU和内存使用
    echo "系统资源:"
    echo "  CPU使用率: $(top -bn1 | grep "Cpu(s)" | awk '{print $2}' | cut -d'%' -f1)%"
    echo "  内存使用: $(free -h | awk 'NR==2{printf "%.1f%% (%s/%s)", $3*100/$2, $3, $2}')"
    echo "  磁盘使用: $(df -h "$APP_DIR" | awk 'NR==2{printf "%s (可用: %s)", $5, $4}')"
    
    echo
    
    # 进程信息
    echo "应用进程:"
    local pids=$(pgrep -f "python.*app.py" 2>/dev/null || true)
    if [[ -n "$pids" ]]; then
        for pid in $pids; do
            echo "  进程 $pid:"
            echo "    CPU: $(ps -p $pid -o %cpu --no-headers 2>/dev/null | xargs)%"
            echo "    内存: $(ps -p $pid -o %mem --no-headers 2>/dev/null | xargs)%"
            echo "    运行时间: $(ps -p $pid -o etime --no-headers 2>/dev/null | xargs)"
        done
    else
        echo "  未找到应用进程"
    fi
    
    echo
    
    # 网络连接
    echo "网络连接:"
    local connections=$(netstat -an 2>/dev/null | grep ":5000 " | wc -l)
    echo "  活跃连接数: $connections"
    
    # 最近请求统计
    if [[ -f "$APP_DIR/logs/app.log" ]]; then
        local recent_requests=$(tail -100 "$APP_DIR/logs/app.log" | grep "收到请求" | wc -l)
        echo "  最近请求: $recent_requests (最近100条日志中)"
    fi
    
    echo "=================================="
}

# 清理功能
cleanup() {
    log_info "清理临时文件和日志..."
    
    echo
    echo "=================================="
    echo "清理操作"
    echo "=================================="
    
    # 清理临时文件
    echo "1. 清理临时文件..."
    local temp_files=$(find /tmp -name "image_extractor_*" 2>/dev/null | wc -l)
    if [[ $temp_files -gt 0 ]]; then
        find /tmp -name "image_extractor_*" -mtime +1 -delete 2>/dev/null || true
        echo "   清理了 $temp_files 个临时文件"
    else
        echo "   没有需要清理的临时文件"
    fi
    
    # 清理旧日志
    echo
    echo "2. 清理旧日志文件..."
    local old_logs=$(find "$APP_DIR/logs" -name "*.log" -mtime +30 2>/dev/null | wc -l)
    if [[ $old_logs -gt 0 ]]; then
        find "$APP_DIR/logs" -name "*.log" -mtime +30 -delete 2>/dev/null || true
        echo "   清理了 $old_logs 个旧日志文件"
    else
        echo "   没有需要清理的旧日志文件"
    fi
    
    # 清理上传文件
    echo
    echo "3. 清理上传文件..."
    local upload_files=$(find "$APP_DIR/uploads" -type f -mtime +7 2>/dev/null | wc -l)
    if [[ $upload_files -gt 0 ]]; then
        find "$APP_DIR/uploads" -type f -mtime +7 -delete 2>/dev/null || true
        echo "   清理了 $upload_files 个上传文件"
    else
        echo "   没有需要清理的上传文件"
    fi
    
    echo
    echo "=================================="
    log_success "清理完成"
}

# 显示帮助信息
show_help() {
    echo
    echo "=================================="
    echo "图片信息提取工具服务管理脚本"
    echo "=================================="
    echo
    echo "用法: $0 [命令] [选项]"
    echo
    echo "命令:"
    echo "  start           启动服务"
    echo "  stop            停止服务"
    echo "  restart         重启服务"
    echo "  status          查看服务状态"
    echo "  logs [行数]     显示日志 (默认50行)"
    echo "  logs -f         实时跟踪日志"
    echo "  test            测试API接口"
    echo "  monitor         性能监控"
    echo "  cleanup         清理临时文件和旧日志"
    echo "  help            显示帮助信息"
    echo
    echo "示例:"
    echo "  $0 start                    # 启动服务"
    echo "  $0 status                   # 查看状态"
    echo "  $0 logs 100                 # 显示最近100行日志"
    echo "  $0 logs -f                  # 实时跟踪日志"
    echo "  $0 test                     # 测试API"
    echo "  $0 monitor                  # 性能监控"
    echo "  $0 cleanup                  # 清理文件"
    echo
    echo "服务信息:"
    echo "  应用目录: $APP_DIR"
    echo "  服务名称: $SERVICE_NAME"
    echo "  监听端口: 5000"
    echo "  配置文件: $APP_DIR/.env"
    echo "=================================="
}

# 主函数
main() {
    # 检查应用目录
    check_app_dir
    
    # 解析命令行参数
    case "${1:-}" in
        start)
            start_service
            ;;
        stop)
            stop_service
            ;;
        restart)
            restart_service
            ;;
        status)
            show_service_status
            ;;
        logs)
            if [[ "${2:-}" == "-f" ]]; then
                show_logs 50 true
            else
                show_logs "${2:-50}" false
            fi
            ;;
        test)
            test_api
            ;;
        monitor)
            performance_monitor
            ;;
        cleanup)
            cleanup
            ;;
        help|--help|-h)
            show_help
            ;;
        *)
            log_error "未知命令: ${1:-}"
            show_help
            exit 1
            ;;
    esac
}

# 执行主函数
main "$@"
