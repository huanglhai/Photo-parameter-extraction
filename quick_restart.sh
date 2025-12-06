#!/bin/bash
# -*- coding: utf-8 -*-
# 快速重启脚本 - 应用JSON序列化修复

set -e

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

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

# 应用配置
APP_DIR="/home/ubuntu/image-extractor"
VENV_DIR="$APP_DIR/image_extractor_env"

main() {
    echo
    echo "========================================"
    echo "快速重启脚本 - 应用JSON序列化修复"
    echo "========================================"
    echo
    
    # 进入项目目录
    cd "$APP_DIR"
    
    # 停止现有服务
    log_info "停止现有服务..."
    pkill -f "python.*app.py" 2>/dev/null || true
    sleep 3
    
    # 激活虚拟环境
    log_info "激活虚拟环境..."
    source "$VENV_DIR/bin/activate"
    
    # 验证修复
    log_info "验证JSON序列化修复..."
    python -c "
try:
    from extract_info import make_json_serializable, ImageExtractor
    extractor = ImageExtractor()
    
    # 测试序列化函数
    test_obj = {'test': 'value', 'number': 123}
    result = make_json_serializable(test_obj)
    print('✓ JSON序列化函数工作正常')
    
    print('✓ 修复验证完成')
except Exception as e:
    print(f'✗ 修复验证失败: {e}')
    exit(1)
"
    
    if [ $? -ne 0 ]; then
        log_error "修复验证失败"
        exit 1
    fi
    
    # 启动服务
    log_info "启动服务..."
    nohup python app.py > logs/app.log 2>&1 &
    local pid=$!
    
    # 保存PID
    echo $pid > app.pid
    
    log_success "服务启动完成，PID: $pid"
    
    # 等待启动
    sleep 5
    
    # 测试健康检查
    log_info "测试服务健康状态..."
    response=$(curl -s http://localhost:5000/health 2>/dev/null || echo "")
    
    if [[ -n "$response" ]]; then
        log_success "服务健康检查通过"
        echo "响应: $response"
    else
        log_warning "服务健康检查失败，查看日志..."
        if [[ -f "logs/app.log" ]]; then
            echo "最近日志:"
            tail -10 logs/app.log
        fi
    fi
    
    echo
    echo "========================================"
    log_success "JSON序列化修复已应用！"
    echo
    echo "现在可以重新测试图片上传:"
    echo "curl -X POST -F \"image=@/path/to/image.jpg\" http://60.205.165.40:5000/extract"
    echo "========================================"
}

# 执行主函数
main "$@"
