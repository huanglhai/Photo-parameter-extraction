#!/bin/bash
# -*- coding: utf-8 -*-
# 快速修复脚本 - 安装Flask并验证修复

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

# 安装Flask
install_flask() {
    log_info "安装Flask..."
    
    cd "$APP_DIR"
    
    # 直接使用虚拟环境的pip安装
    "$VENV_DIR/bin/pip" install --upgrade pip
    "$VENV_DIR/bin/pip" install Flask==2.3.3
    
    log_success "Flask安装完成"
    
    # 验证安装
    "$VENV_DIR/bin/python" -c "
import Flask
print(f'✓ Flask版本: {Flask.__version__}')
"
}

# 测试语法修复
test_syntax() {
    log_info "测试Python语法..."
    
    cd "$APP_DIR"
    
    # 测试extract_info.py语法
    "$VENV_DIR/bin/python" -m py_compile extract_info.py
    if [ $? -eq 0 ]; then
        log_success "extract_info.py 语法检查通过"
    else
        log_error "extract_info.py 语法错误"
        return 1
    fi
    
    # 测试app.py语法
    "$VENV_DIR/bin/python" -m py_compile app.py
    if [ $? -eq 0 ]; then
        log_success "app.py 语法检查通过"
    else
        log_error "app.py 语法错误"
        return 1
    fi
    
    # 测试导入
    "$VENV_DIR/bin/python" -c "
try:
    from extract_info import ImageExtractor
    print('✓ extract_info模块导入成功')
except Exception as e:
    print(f'✗ extract_info模块导入失败: {e}')
    exit(1)
    
try:
    from app import create_app
    app = create_app()
    print('✓ Flask应用创建成功')
except Exception as e:
    print(f'✗ Flask应用创建失败: {e}')
    exit(1)
"
    
    if [ $? -eq 0 ]; then
        log_success "模块导入测试通过"
    else
        log_error "模块导入测试失败"
        return 1
    fi
}

# 快速启动测试
quick_start_test() {
    log_info "快速启动测试..."
    
    cd "$APP_DIR"
    
    # 停止现有进程
    pkill -f "python.*app.py" 2>/dev/null || true
    sleep 2
    
    # 创建日志目录
    mkdir -p logs
    
    # 启动应用（后台运行）
    log_info "启动应用..."
    nohup "$VENV_DIR/bin/python" app.py > logs/app.log 2>&1 &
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
            sleep 2
            response=$(curl -s http://localhost:5000/health 2>/dev/null || echo "")
            if [[ -n "$response" ]]; then
                log_success "API健康检查通过"
                echo "响应内容: $response"
            else
                log_warning "API健康检查失败，但服务在运行"
            fi
        else
            log_warning "端口5000未监听"
            
            # 查看日志
            if [[ -f "logs/app.log" ]]; then
                echo "应用日志:"
                tail -20 logs/app.log
            fi
        fi
    else
        log_error "应用启动失败"
        
        # 查看日志
        if [[ -f "logs/app.log" ]]; then
            echo "应用日志:"
            cat logs/app.log
        fi
        return 1
    fi
}

# 显示最终状态
show_final_status() {
    log_info "显示最终状态..."
    
    echo
    echo "=================================="
    echo "修复完成状态"
    echo "=================================="
    
    # 进程状态
    echo "进程状态:"
    local pids=$(pgrep -f "python.*app.py" 2>/dev/null || true)
    if [[ -n "$pids" ]]; then
        echo "  ✓ Python进程: $pids"
        for pid in $pids; do
            echo "    PID $pid: $(ps -p $pid -o comm,etime,pcpu,pmem --no-headers 2>/dev/null || echo '无法获取信息')"
        done
    else
        echo "  ✗ Python进程: 未找到"
    fi
    
    # 端口状态
    echo
    echo "端口状态:"
    if netstat -tlnp 2>/dev/null | grep -q ":5000 "; then
        echo "  ✓ 5000端口: 正在监听"
        local pid=$(netstat -tlnp 2>/dev/null | grep ":5000 " | awk '{print $7}' | cut -d'/' -f1)
        if [[ -n "$pid" ]]; then
            echo "    监听进程: $pid"
        fi
    else
        echo "  ✗ 5000端口: 未监听"
    fi
    
    # Python包状态
    echo
    echo "Python包状态:"
    cd "$APP_DIR"
    
    packages=("Flask" "PIL" "requests")
    for pkg in "${packages[@]}"; do
        if "$VENV_DIR/bin/python" -c "import $pkg" 2>/dev/null; then
            if [[ "$pkg" == "Flask" ]]; then
                version=$("$VENV_DIR/bin/python" -c "import $pkg; print($pkg.__version__)" 2>/dev/null || echo "未知")
                echo "  ✓ $pkg: $version"
            else
                echo "  ✓ $pkg: 已安装"
            fi
        else
            echo "  ✗ $pkg: 未安装"
        fi
    done
    
    echo "=================================="
}

# 主函数
main() {
    echo
    echo "========================================"
    echo "图片信息提取工具 - 快速修复脚本"
    echo "========================================"
    echo
    
    # 1. 安装Flask
    install_flask
    
    echo
    
    # 2. 测试语法修复
    test_syntax
    
    echo
    
    # 3. 快速启动测试
    quick_start_test
    
    echo
    
    # 4. 显示最终状态
    show_final_status
    
    echo
    echo "========================================"
    log_success "快速修复完成！"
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
