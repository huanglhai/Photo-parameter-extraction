#!/bin/bash
# -*- coding: utf-8 -*-
# 快速修复Dify URL处理问题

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

APP_DIR="/home/ubuntu/image-extractor"

# 快速检查服务状态
check_service_status() {
    log_info "检查服务状态..."
    
    cd "$APP_DIR"
    
    # 检查服务是否运行
    if pgrep -f "python.*app.py" > /dev/null; then
        log_success "服务正在运行"
        pid=$(pgrep -f "python.*app.py")
        echo "服务PID: $pid"
        
        # 测试健康检查
        health_response=$(curl -s http://localhost:5000/health 2>/dev/null || echo "")
        if [[ -n "$health_response" ]]; then
            log_success "健康检查通过"
            echo "服务响应正常"
        else
            log_warning "健康检查失败"
        fi
    else
        log_warning "服务未运行，将启动服务"
        return 1
    fi
}

# 快速应用修复
apply_quick_fix() {
    log_info "应用Dify URL处理修复..."
    
    # 创建修复后的app.py
    cat > "$APP_DIR/app.py" << 'EOF'
#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
图片信息提取API服务 - Dify URL版本
专门处理Dify平台的URL文件对象
"""

import os
import sys
import logging
import json
import tempfile
import base64
from datetime import datetime
from flask import Flask, request, jsonify, Response
from werkzeug.utils import secure_filename
import uuid
import requests

# 导入自定义模块
from extract_info import ImageExtractor, make_json_serializable
from config import Config

# 创建Flask应用
app = Flask(__name__)

# 加载配置
app.config.from_object(Config)

# 配置日志
def setup_logging():
    """设置日志配置"""
    if not os.path.exists('logs'):
        os.makedirs('logs')
    
    formatter = logging.Formatter('%(asctime)s %(levelname)s %(name)s: %(message)s')
    
    file_handler = logging.FileHandler('logs/app.log', encoding='utf-8')
    file_handler.setFormatter(formatter)
    file_handler.setLevel(logging.INFO)
    
    console_handler = logging.StreamHandler()
    console_handler.setFormatter(formatter)
    console_handler.setLevel(logging.INFO)
    
    app.logger.addHandler(file_handler)
    app.logger.addHandler(console_handler)
    app.logger.setLevel(logging.INFO)
    
    return app.logger

logger = setup_logging()
extractor = ImageExtractor()

def create_response(success=True, data=None, error=None, message=None):
    """创建统一格式的响应"""
    response = {
        'success': success,
        'timestamp': datetime.now().isoformat()
    }
    
    if success:
        if data:
            serializable_data = make_json_serializable(data)
            response['data'] = serializable_data
        if message:
            response['message'] = message
    else:
        if error:
            response['error'] = error
        if message:
            response['message'] = message
    
    json_str = json.dumps(response, ensure_ascii=False, indent=2)
    return Response(json_str, mimetype='application/json')

def get_dify_base_urls():
    """获取Dify基础URL列表"""
    base_urls = [
        'https://api.dify.ai',
        'https://cloud.dify.ai', 
        'https://app.dify.ai',
        'https://ai.dify.ai',
        'https://demo.dify.ai'
    ]
    
    # 尝试从环境变量获取Dify URL
    if 'DIFY_BASE_URL' in os.environ:
        base_urls.insert(0, os.environ['DIFY_BASE_URL'])
    
    return base_urls

def build_full_dify_url(relative_url):
    """构建完整的Dify URL"""
    base_urls = get_dify_base_urls()
    
    logger.info(f"构建完整URL，相对路径: {relative_url}")
    
    for base_url in base_urls:
        full_url = base_url + relative_url
        try:
            logger.info(f"测试URL: {full_url}")
            response = requests.head(full_url, timeout=10, allow_redirects=True)
            if response.status_code == 200:
                logger.info(f"找到可用URL: {full_url}")
                return full_url
        except Exception as e:
            logger.debug(f"URL测试失败: {full_url}, 错误: {str(e)}")
            continue
    
    # 如果都失败了，尝试不同的端口
    for base_url in base_urls:
        for port in [':80', ':443', ':3000', ':8000', ':5000']:
            url_with_port = base_url.replace(':443', '').replace(':80', '') + port + relative_url
            try:
                response = requests.head(url_with_port, timeout=5, allow_redirects=True)
                if response.status_code == 200:
                    logger.info(f"找到可用URL(带端口): {url_with_port}")
                    return url_with_port
            except:
                continue
    
    # 返回第一个作为默认值
    default_url = base_urls[0] + relative_url
    logger.warning(f"无法找到可用URL，使用默认值: {default_url}")
    return default_url

def download_from_dify_url(dify_data):
    """从Dify URL下载文件"""
    try:
        filename = dify_data.get('filename', 'image.jpg')
        mime_type = dify_data.get('mime_type', '')
        size = dify_data.get('size', 0)
        
        logger.info(f"准备下载文件: {filename}, 类型: {mime_type}, 预期大小: {size}")
        
        # 获取URL
        file_url = None
        if 'url' in dify_data and dify_data['url']:
            file_url = dify_data['url']
        elif 'remote_url' in dify_data and dify_data['remote_url']:
            file_url = dify_data['remote_url']
        
        if not file_url:
            raise ValueError("未找到文件URL")
        
        # 构建完整URL
        if file_url.startswith('/'):
            full_url = build_full_dify_url(file_url)
        else:
            full_url = file_url
        
        logger.info(f"开始下载文件: {full_url}")
        
        # 下载文件
        headers = {
            'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
            'Accept': 'image/*,*/*;q=0.8',
            'Accept-Language': 'zh-CN,zh;q=0.9,en;q=0.8',
            'Cache-Control': 'no-cache',
            'Pragma': 'no-cache'
        }
        
        response = requests.get(full_url, headers=headers, timeout=30, stream=True)
        response.raise_for_status()
        
        # 检查响应类型
        content_type = response.headers.get('Content-Type', '')
        logger.info(f"响应Content-Type: {content_type}")
        content_length = response.headers.get('Content-Length', 'unknown')
        logger.info(f"响应Content-Length: {content_length}")
        
        # 创建临时文件
        temp_dir = tempfile.gettempdir()
        temp_filename = f"{uuid.uuid4()}_{secure_filename(filename)}"
        temp_path = os.path.join(temp_dir, temp_filename)
        
        # 保存文件
        with open(temp_path, 'wb') as f:
            for chunk in response.iter_content(chunk_size=8192):
                f.write(chunk)
        
        actual_size = os.path.getsize(temp_path)
        logger.info(f"文件下载完成: {temp_path}, 实际大小: {actual_size} bytes")
        
        if actual_size == 0:
            os.remove(temp_path)
            raise ValueError("下载的文件为空")
        
        return temp_path, filename
        
    except Exception as e:
        logger.error(f"下载文件失败: {str(e)}")
        raise

@app.route('/health', methods=['GET'])
def health_check():
    """健康检查接口"""
    return create_response(
        success=True,
        message='服务运行正常',
        data={
            'status': 'healthy',
            'version': '1.4.0',
            'dify_support': 'URL_ONLY',
            'timestamp': datetime.now().isoformat()
        }
    )

@app.route('/extract', methods=['POST'])
def extract_image_info():
    """提取图片信息的主接口"""
    temp_file_path = None
    
    try:
        if request.is_json:
            json_data = request.get_json()
            logger.info(f"收到JSON请求，键: {list(json_data.keys()) if json_data else 'None'}")
            
            if 'pic' in json_data:
                pic_data = json_data['pic']
                logger.info(f"处理pic对象: {pic_data}")
                
                # 处理Dify URL文件对象
                temp_file_path, filename = download_from_dify_url(pic_data)
                
            else:
                return create_response(
                    success=False,
                    error='NO_PIC_FIELD',
                    message='JSON请求中未找到pic字段'
                ), 400
        
        elif 'image' in request.files:
            # 传统文件上传
            file = request.files['image']
            if file.filename == '':
                return create_response(
                    success=False,
                    error='EMPTY_FILENAME',
                    message='文件名为空'
                ), 400
            
            temp_dir = tempfile.gettempdir()
            temp_filename = f"{uuid.uuid4()}_{secure_filename(file.filename)}"
            temp_file_path = os.path.join(temp_dir, temp_filename)
            file.save(temp_file_path)
            filename = file.filename
        
        else:
            return create_response(
                success=False,
                error='NO_INPUT',
                message='未找到图片文件'
            ), 400
        
        # 验证文件
        if not temp_file_path or not os.path.exists(temp_file_path):
            return create_response(
                success=False,
                error='FILE_NOT_FOUND',
                message='文件处理失败'
            ), 500
        
        file_size = os.path.getsize(temp_file_path)
        if file_size == 0:
            return create_response(
                success=False,
                error='EMPTY_FILE',
                message='文件为空'
            ), 400
        
        # 验证图片格式
        try:
            from PIL import Image
            with Image.open(temp_file_path) as img:
                img.verify()
            logger.info("图片验证通过")
        except Exception as e:
            return create_response(
                success=False,
                error='INVALID_IMAGE',
                message=f'无效的图片文件: {str(e)}'
            ), 400
        
        # 提取图片信息
        logger.info(f"开始提取图片信息: {temp_file_path}")
        image_info = extractor.extract_all_info(temp_file_path)
        
        logger.info(f"图片信息提取成功: {filename}")
        
        return create_response(
            success=True,
            data=image_info,
            message='图片信息提取成功'
        )
        
    except Exception as e:
        logger.error(f"处理失败: {str(e)}", exc_info=True)
        return create_response(
            success=False,
            error='PROCESSING_ERROR',
            message=f'处理图片时发生错误: {str(e)}'
        ), 500
        
    finally:
        # 清理临时文件
        if temp_file_path and os.path.exists(temp_file_path):
            try:
                os.remove(temp_file_path)
                logger.info(f"临时文件已清理: {temp_file_path}")
            except Exception as e:
                logger.warning(f"清理临时文件失败: {str(e)}")

@app.route('/debug', methods=['POST'])
def debug_request():
    """调试接口"""
    try:
        debug_info = {
            'method': request.method,
            'content_type': request.content_type,
            'is_json': request.is_json,
            'files': list(request.files.keys()),
            'json_data': request.get_json() if request.is_json else None,
            'headers': {k: v for k, v in request.headers.items() if k.lower() not in ['authorization']}
        }
        
        return create_response(
            success=True,
            message='调试信息',
            data=debug_info
        )
        
    except Exception as e:
        return create_response(
            success=False,
            error='DEBUG_ERROR',
            message=f'调试失败: {str(e)}'
        ), 500

@app.route('/test_url', methods=['POST'])
def test_url():
    """测试URL可访问性"""
    try:
        json_data = request.get_json()
        if not json_data or 'url' not in json_data:
            return create_response(
                success=False,
                error='MISSING_URL',
                message='请提供URL'
            ), 400
        
        url = json_data['url']
        
        if url.startswith('/'):
            full_url = build_full_dify_url(url)
        else:
            full_url = url
        
        try:
            response = requests.head(full_url, timeout=10, allow_redirects=True)
            return create_response(
                success=True,
                message='URL测试完成',
                data={
                    'original_url': url,
                    'full_url': full_url,
                    'status_code': response.status_code,
                    'content_type': response.headers.get('Content-Type', 'unknown'),
                    'content_length': response.headers.get('Content-Length', 'unknown'),
                    'accessible': response.status_code == 200
                }
            )
        except Exception as e:
            return create_response(
                success=False,
                error='TEST_ERROR',
                message=f'URL测试失败: {str(e)}',
                data={'full_url': full_url}
            )
        
    except Exception as e:
        return create_response(
            success=False,
            error='TEST_ERROR',
            message=f'测试失败: {str(e)}'
        ), 500

@app.before_request
def log_request_info():
    """记录请求信息"""
    client_ip = request.environ.get('HTTP_X_FORWARDED_FOR', request.environ.get('REMOTE_ADDR', 'unknown'))
    logger.info(f"{request.method} {request.path} - {client_ip}")
    
    if request.is_json:
        json_data = request.get_json()
        if json_data and 'pic' in json_data:
            pic = json_data['pic']
            logger.info(f"Pic文件: {pic.get('filename', 'N/A')}, URL: {pic.get('url', 'N/A')}")

def main():
    """主函数"""
    try:
        os.makedirs('logs', exist_ok=True)
        os.makedirs('uploads', exist_ok=True)
        
        logger.info("启动图片信息提取服务 (Dify URL版本)")
        logger.info(f"服务地址: http://{app.config['HOST']}:{app.config['PORT']}")
        logger.info("支持Dify URL文件对象")
        
        app.run(
            host=app.config['HOST'],
            port=app.config['PORT'],
            debug=False,
            threaded=True
        )
        
    except Exception as e:
        logger.error(f"启动失败: {str(e)}", exc_info=True)
        sys.exit(1)

if __name__ == '__main__':
    main()
EOF
    
    log_success "修复文件已生成"
}

# 重启服务
restart_service() {
    log_info "重启服务..."
    
    cd "$APP_DIR"
    
    # 停止现有服务
    pkill -f "python.*app.py" 2>/dev/null || true
    sleep 2
    
    # 确保虚拟环境存在
    if [ ! -d "image_extractor_env" ]; then
        log_error "虚拟环境不存在，请先运行部署脚本"
        return 1
    fi
    
    # 激活虚拟环境并启动服务
    source image_extractor_env/bin/activate
    
    # 检查依赖
    pip install requests Pillow 2>/dev/null || true
    
    # 启动服务
    nohup python app.py > logs/app.log 2>&1 &
    local pid=$!
    
    echo $pid > app.pid
    
    log_success "服务启动完成，PID: $pid"
    
    # 等待启动
    sleep 3
    
    # 测试服务
    health_response=$(curl -s http://localhost:5000/health 2>/dev/null || echo "")
    if [[ -n "$health_response" ]]; then
        log_success "服务健康检查通过"
    else
        log_warning "健康检查失败，查看日志..."
        if [[ -f "logs/app.log" ]]; then
            echo "最近日志:"
            tail -10 logs/app.log
        fi
    fi
}

# 测试修复
test_fix() {
    log_info "测试修复效果..."
    
    # 使用您提供的实际数据
    test_data='{
        "pic": {
            "dify_model_identity": "__dify__file__",
            "id": null,
            "tenant_id": "113bd31e-1e5b-47df-95e2-c1013ae008f7",
            "type": "image",
            "transfer_method": "local_file",
            "remote_url": "/files/9591564e-2893-43c1-bb24-5b78f0769209/file-preview?timestamp=1764872445&nonce=a296d8e25b780f48c8a622106fdce236&sign=2WOufBy3CamxcFBscbIe511nIr0DAAGnW3xf-SF7PWo%3D",
            "related_id": "9591564e-2893-43c1-bb24-5b78f0769209",
            "filename": "微信图片_20251205020545_123_228.jpg",
            "extension": ".jpg",
            "mime_type": "image/jpeg",
            "size": 8729646,
            "url": "/files/9591564e-2893-43c1-bb24-5b78f0769209/file-preview?timestamp=1764872446&nonce=b961489bbaac68c1bbf22ebde87a9e50&sign=YPqEv3keLWETPR9cIRf_GWR7L_KS7L65u4xeqExnzhk%3D"
        }
    }'
    
    log_info "测试调试接口..."
    debug_response=$(curl -s -X POST \
        -H "Content-Type: application/json" \
        -d "$test_data" \
        http://localhost:5000/debug 2>/dev/null || echo "")
    
    if [[ -n "$debug_response" ]]; then
        log_success "调试接口测试成功"
        echo "调试信息:"
        echo "$debug_response" | head -20
    else
        log_warning "调试接口测试失败"
    fi
    
    echo
    log_info "测试URL转换..."
    
    url_test='{"url": "/files/9591564e-2893-43c1-bb24-5b78f0769209/file-preview?timestamp=1764872446&nonce=b961489bbaac68c1bbf22ebde87a9e50&sign=YPqEv3keLWETPR9cIRf_GWR7L_KS7L65u4xeqExnzhk%3D"}'
    
    url_response=$(curl -s -X POST \
        -H "Content-Type: application/json" \
        -d "$url_test" \
        http://localhost:5000/test_url 2>/dev/null || echo "")
    
    if [[ -n "$url_response" ]]; then
        log_success "URL转换测试完成"
        echo "URL测试结果:"
        echo "$url_response"
    else
        log_warning "URL转换测试失败"
    fi
}

# 主函数
main() {
    echo
    echo "========================================"
    echo "快速修复Dify URL处理问题"
    echo "========================================"
    echo
    
    # 检查服务状态
    if ! check_service_status; then
        log_warning "服务需要启动"
    fi
    
    echo
    
    # 应用修复
    apply_quick_fix
    
    echo
    
    # 重启服务
    restart_service
    
    echo
    
    # 测试修复
    test_fix
    
    echo
    echo "========================================"
    log_success "快速修复完成！"
    echo
    echo "修复内容："
    echo "1. ✅ 专门处理Dify URL文件对象"
    echo "2. ✅ 智能发现Dify基础URL"
    echo "3. ✅ 多端口尝试连接"
    echo "4. ✅ 增强的错误处理"
    echo "5. ✅ 详细的日志记录"
    echo
    echo "现在可以继续在Dify中测试了！"
    echo "Dify配置保持不变："
    echo "• URL: http://60.205.165.40:5000/extract"
    echo "• 方法: POST"
    echo "• Content-Type: application/json"
    echo "• 请求体: {{pic}}"
    echo
    echo "如果还有问题，查看日志："
    echo "tail -f logs/app.log"
    echo "========================================"
}

# 执行主函数
main "$@"
