#!/bin/bash
# -*- coding: utf-8 -*-
# 诊断和修复脚本 - 彻底解决Flask模块问题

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
    echo -l "${YELLOW}[WARNING]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# 彻底诊断环境
diagnose_environment() {
    log_info "彻底诊断环境..."
    
    echo "=================================="
    echo "环境诊断信息"
    echo "=================================="
    
    # 1. 检查虚拟环境目录
    echo "1. 虚拟环境目录检查:"
    if [[ -d "$VENV_DIR" ]]; then
        echo "  ✓ 虚拟环境目录存在: $VENV_DIR"
        echo "  目录内容:"
        ls -la "$VENV_DIR/bin/" | head -10
    else
        echo "  ✗ 虚拟环境目录不存在: $VENV_DIR"
        return 1
    fi
    
    # 2. 检查Python可执行文件
    echo
    echo "2. Python可执行文件检查:"
    local python_exe="$VENV_DIR/bin/python"
    if [[ -f "$python_exe" ]]; then
        echo "  ✓ Python可执行文件存在: $python_exe"
        echo "  Python版本:"
        "$python_exe" --version
        echo "  Python路径:"
        "$python_exe" -c "import sys; print('Python路径:', sys.executable)"
        echo "  sys.path:"
        "$python_exe" -c "import sys; print('\n'.join(sys.path))"
    else
        echo "  ✗ Python可执行文件不存在: $python_exe"
        return 1
    fi
    
    # 3. 检查pip
    echo
    echo "3. pip检查:"
    local pip_exe="$VENV_DIR/bin/pip"
    if [[ -f "$pip_exe" ]]; then
        echo "  ✓ pip可执行文件存在: $pip_exe"
        echo "  pip版本:"
        "$pip_exe" --version
        echo "  已安装的包:"
        "$pip_exe" list
    else
        echo "  ✗ pip可执行文件不存在: $pip_exe"
        return 1
    fi
    
    # 4. 检查Flask安装状态
    echo
    echo "4. Flask安装状态检查:"
    "$python_exe" -c "
try:
    import flask
    print('  ✓ Flask模块已安装')
    print('  Flask版本:', flask.__version__)
    print('  Flask路径:', flask.__file__)
except ImportError as e:
    print('  ✗ Flask模块导入失败:', e)
except Exception as e:
    print('  ? Flask导入异常:', e)
"
    
    # 5. 检查Flask包文件
    echo
    echo "5. Flask包文件检查:"
    local flask_dir="$VENV_DIR/lib/python*/site-packages/Flask*"
    if ls $flask_dir 1> /dev/null 2>&1; then
        echo "  ✓ Flask包文件存在:"
        ls -la $flask_dir
    else
        echo "  ✗ Flask包文件不存在"
    fi
    
    echo "=================================="
}

# 重建虚拟环境
rebuild_venv() {
    log_info "重建虚拟环境..."
    
    cd "$APP_DIR"
    
    # 备份现有虚拟环境
    if [[ -d "$VENV_DIR" ]]; then
        log_info "备份现有虚拟环境..."
        mv "$VENV_DIR" "${VENV_DIR}.backup.$(date +%Y%m%d_%H%M%S)"
    fi
    
    # 创建新的虚拟环境
    log_info "创建新的虚拟环境..."
    python3 -m venv "$VENV_DIR"
    
    # 升级pip
    log_info "升级pip..."
    "$VENV_DIR/bin/pip" install --upgrade pip
    
    # 安装Flask
    log_info "安装Flask..."
    "$VENV_DIR/bin/pip" install Flask==2.3.3
    
    # 安装其他依赖
    log_info "安装其他依赖..."
    "$VENV_DIR/bin/pip" install Pillow requests
    
    log_success "虚拟环境重建完成"
}

# 测试Flask安装
test_flask() {
    log_info "测试Flask安装..."
    
    local python_exe="$VENV_DIR/bin/python"
    
    # 测试1: 基本导入
    echo "测试1: 基本导入测试"
    "$python_exe" -c "
import sys
print('Python可执行文件:', sys.executable)
print('Python版本:', sys.version)
print()
try:
    import flask
    print('✓ Flask导入成功')
    print('Flask版本:', flask.__version__)
    print('Flask路径:', flask.__file__)
except ImportError as e:
    print('✗ Flask导入失败:', e)
    sys.exit(1)
"
    
    if [ $? -ne 0 ]; then
        log_error "Flask导入测试失败"
        return 1
    fi
    
    # 测试2: 创建Flask应用
    echo
    echo "测试2: Flask应用创建测试"
    "$python_exe" -c "
try:
    from flask import Flask
    app = Flask(__name__)
    
    @app.route('/test')
    def test():
        return 'Hello World'
    
    print('✓ Flask应用创建成功')
    print('✓ 路由定义成功')
    print('✓ 应用配置成功')
except Exception as e:
    print('✗ Flask应用创建失败:', e)
    import traceback
    traceback.print_exc()
    sys.exit(1)
"
    
    if [ $? -ne 0 ]; then
        log_error "Flask应用创建测试失败"
        return 1
    fi
    
    log_success "Flask安装测试通过"
}

# 启动服务测试
start_service_test() {
    log_info "启动服务测试..."
    
    cd "$APP_DIR"
    
    # 停止现有进程
    pkill -f "python.*app.py" 2>/dev/null || true
    sleep 2
    
    # 创建日志目录
    mkdir -p logs
    
    # 启动应用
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
                return 0
            else
                log_warning "API健康检查失败，但服务在运行"
                return 0
            fi
        else
            log_warning "端口5000未监听"
            
            # 查看日志
            if [[ -f "logs/app.log" ]]; then
                echo "应用日志:"
                tail -20 logs/app.log
            fi
            return 1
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

# 主函数
main() {
    echo
    echo "========================================"
    echo "图片信息提取工具 - 诊断和修复脚本"
    echo "========================================"
    echo
    
    # 1. 诊断环境
    diagnose_environment
    
    echo
    
    # 2. 重建虚拟环境
    rebuild_venv
    
    echo
    
    # 3. 测试Flask安装
    test_flask
    
    echo
    
    # 4. 启动服务测试
    start_service_test
    
    echo
    echo "========================================"
    if [ $? -eq 0 ]; then
        log_success "诊断和修复完成！服务正常运行"
    else
        log_error "诊断和修复失败，需要进一步排查"
    fi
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
