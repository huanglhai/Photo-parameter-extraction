#!/bin/bash
# -*- coding: utf-8 -*-
# 紧急修复脚本 - 快速诊断和解决服务启动问题

set -e

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# 应用配置
APP_DIR="/home/ubuntu/image-extractor"
VENV_DIR="$APP_DIR/image_extractor_env"
SERVICE_NAME="image-extractor"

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

# 诊断systemd服务
diagnose_systemd() {
    log_info "诊断systemd服务..."
    
    echo "=================================="
    echo "SystemD服务诊断"
    echo "=================================="
    
    # 检查服务文件
    echo "1. 检查systemd服务文件:"
    if [[ -f "/etc/systemd/system/$SERVICE_NAME.service" ]]; then
        echo "   ✓ 服务文件存在"
        echo "   服务文件内容:"
        cat "/etc/systemd/system/$SERVICE_NAME.service" | sed 's/^/     /'
    else
        echo "   ✗ 服务文件不存在"
        return 1
    fi
    
    echo
    echo "2. 检查服务状态详情:"
    sudo systemctl status "$SERVICE_NAME" --no-pager || true
    
    echo
    echo "3. 查看服务启动日志:"
    sudo journalctl -u "$SERVICE_NAME" -n 20 --no-pager || true
    
    echo "=================================="
}

# 手动启动测试
manual_start_test() {
    log_info "手动启动测试..."
    
    echo "=================================="
    echo "手动启动测试"
    echo "=================================="
    
    # 切换到应用目录
    cd "$APP_DIR"
    
    echo "1. 检查应用目录:"
    pwd
    ls -la
    
    echo
    echo "2. 检查虚拟环境:"
    if [[ -d "$VENV_DIR" ]]; then
        echo "   ✓ 虚拟环境存在"
        source "$VENV_DIR/bin/activate"
        echo "   Python版本: $(python --version)"
        echo "   Python路径: $(which python)"
    else
        echo "   ✗ 虚拟环境不存在"
        return 1
    fi
    
    echo
    echo "3. 检查依赖包:"
    python -c "
import sys
try:
    import Flask
    print('✓ Flask:', Flask.__version__)
except ImportError as e:
    print('✗ Flask:', e)
    
try:
    import PIL
    print('✓ PIL:', PIL.__version__)
except ImportError as e:
    print('✗ PIL:', e)
    
try:
    import requests
    print('✓ requests:', requests.__version__)
except ImportError as e:
    print('✗ requests:', e)
"
    
    echo
    echo "4. 检查应用文件:"
    if [[ -f "app.py" ]]; then
        echo "   ✓ app.py存在"
        echo "   文件大小: $(wc -l < app.py) 行"
    else
        echo "   ✗ app.py不存在"
        return 1
    fi
    
    if [[ -f "config.py" ]]; then
        echo "   ✓ config.py存在"
    else
        echo "   ✗ config.py不存在"
        return 1
    fi
    
    if [[ -f "extract_info.py" ]]; then
        echo "   ✓ extract_info.py存在"
    else
        echo "   ✗ extract_info.py不存在"
        return 1
    fi
    
    echo
    echo "5. 测试Python导入:"
    python -c "
try:
    from app import create_app
    app = create_app()
    print('✅ Flask应用创建成功')
except Exception as e:
    print('❌ Flask应用创建失败:', e)
    import traceback
    traceback.print_exc()
"
    
    echo
    echo "6. 尝试直接启动应用:"
    echo "   启动命令: python app.py"
    
    # 创建日志目录
    mkdir -p logs
    
    # 前台启动应用（10秒超时）
    timeout 10s python app.py &
    local pid=$!
    
    sleep 3
    
    if kill -0 $pid 2>/dev/null; then
        echo "   ✅ 应用启动成功，PID: $pid"
        
        # 测试健康检查
        sleep 2
        if curl -s http://localhost:5000/health >/dev/null 2>&1; then
            echo "   ✅ 健康检查通过"
        else
            echo "   ⚠️ 健康检查失败，但进程在运行"
        fi
        
        # 停止测试进程
        kill $pid 2>/dev/null || true
        sleep 1
        
    else
        echo "   ❌ 应用启动失败"
        return 1
    fi
    
    echo "=================================="
}

# 修复systemd服务
fix_systemd_service() {
    log_info "修复systemd服务配置..."
    
    echo "=================================="
    echo "修复SystemD服务"
    echo "=================================="
    
    # 停止现有服务
    sudo systemctl stop "$SERVICE_NAME" 2>/dev/null || true
    sudo systemctl disable "$SERVICE_NAME" 2>/dev/null || true
    
    # 创建新的服务文件
    log_info "创建新的systemd服务文件..."
    
    sudo tee "/etc/systemd/system/$SERVICE_NAME.service" > /dev/null << 'EOF'
[Unit]
Description=Image Information Extractor Service
After=network.target

[Service]
Type=simple
User=ubuntu
Group=ubuntu
WorkingDirectory=/home/ubuntu/image-extractor
Environment=PATH=/home/ubuntu/image-extractor/image_extractor_env/bin
Environment=FLASK_APP=app.py
Environment=FLASK_ENV=production
ExecStart=/home/ubuntu/image-extractor/image_extractor_env/bin/python app.py
ExecReload=/bin/kill -s HUP $MAINPID
Restart=always
RestartSec=10
StandardOutput=append:/home/ubuntu/image-extractor/logs/systemd.log
StandardError=append:/home/ubuntu/image-extractor/logs/systemd_error.log
SyslogIdentifier=image-extractor

[Install]
WantedBy=multi-user.target
EOF
    
    # 重新加载systemd
    sudo systemctl daemon-reload
    
    # 启用服务
    sudo systemctl enable "$SERVICE_NAME"
    
    log_success "systemd服务配置修复完成"
    
    echo "=================================="
}

# 简化启动方式
simple_start() {
    log_info "使用简化方式启动服务..."
    
    echo "=================================="
    echo "简化启动"
    echo "=================================="
    
    # 切换到应用目录
    cd "$APP_DIR"
    
    # 停止所有现有进程
    pkill -f "python.*app.py" 2>/dev/null || true
    sleep 2
    
    # 激活虚拟环境
    source "$VENV_DIR/bin/activate"
    
    # 设置环境变量
    export FLASK_APP=app.py
    export FLASK_ENV=production
    export HOST=0.0.0.0
    export PORT=5000
    
    # 创建日志目录
    mkdir -p logs
    
    # 启动应用
    log_info "启动Flask应用..."
    nohup python app.py > logs/app.log 2>&1 &
    local pid=$!
    
    # 保存PID
    echo $pid > app.pid
    
    log_success "应用启动成功，PID: $pid"
    
    # 等待启动
    sleep 5
    
    # 检查进程
    if kill -0 $pid 2>/dev/null; then
        log_success "进程运行正常"
        
        # 检查端口
        if netstat -tlnp 2>/dev/null | grep -q ":5000 "; then
            log_success "端口5000正在监听"
            
            # 测试API
            if curl -s http://localhost:5000/health >/dev/null 2>&1; then
                log_success "API健康检查通过"
            else
                log_warning "API健康检查失败"
            fi
        else
            log_warning "端口5000未监听"
        fi
    else
        log_error "进程启动失败"
        
        # 查看日志
        if [[ -f "logs/app.log" ]]; then
            echo "应用日志:"
            tail -20 logs/app.log
        fi
        return 1
    fi
    
    echo "=================================="
}

# 主修复流程
main() {
    echo
    echo "========================================"
    echo "图片信息提取工具 - 紧急修复脚本"
    echo "========================================"
    echo
    
    # 1. 诊断systemd服务
    diagnose_systemd
    
    echo
    
    # 2. 手动启动测试
    manual_start_test
    
    echo
    
    # 3. 修复systemd服务
    fix_systemd_service
    
    echo
    
    # 4. 使用简化方式启动
    simple_start
    
    echo
    echo "========================================"
    log_success "紧急修复完成！"
    echo
    echo "服务状态检查:"
    echo "  进程状态: $(pgrep -f 'python.*app.py' | wc -l) 个进程运行中"
    echo "  端口状态: $(netstat -tlnp 2>/dev/null | grep ':5000 ' | wc -l) 个端口监听"
    echo
    echo "测试命令:"
    echo "  curl http://localhost:5000/health"
    echo "  curl http://localhost:5000/info"
    echo
    echo "管理命令:"
    echo "  ./service.sh status"
    echo "  ./service.sh test"
    echo "========================================"
}

# 执行主函数
main "$@"
