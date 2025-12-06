#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
修复Dify相对URL处理问题的脚本
处理Dify传递的相对路径和完整URL格式
"""

script_content = '''#!/bin/bash
# -*- coding: utf-8 -*-
# 修复Dify相对URL处理脚本

set -e

# 颜色定义
RED='\\033[0;31m'
GREEN='\\033[0;32m'
YELLOW='\\033[1;33m'
BLUE='\\033[0;34m'
NC='\\033[0m'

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

# 修复app.py以处理Dify的相对URL
fix_dify_relative_url() {
    log_info "修复Dify相对URL处理逻辑..."
    
    cat > "$APP_DIR/app.py" << 'EOFF'
#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
图片信息提取API服务
提供RESTful API接口用于提取图片的EXIF信息
支持Dify平台的文件格式，包括相对URL处理
"""

import os
import sys
import logging
import json
import requests
import tempfile
from datetime import datetime
from flask import Flask, request, jsonify, Response
from werkzeug.utils import secure_filename
from werkzeug.exceptions import RequestEntityTooLarge
from urllib.parse import urljoin
import uuid

# 导入自定义模块
from extract_info import ImageExtractor, make_json_serializable
from config import Config

# 创建Flask应用
app = Flask(__name__)

# 加载配置
app.config.from_object(Config)

# Dify基础URL配置（可以根据实际情况调整）
DIFY_BASE_URLS = [
    "https://api.dify.ai",
    "https://cloud.dify.ai",
    "http://localhost:5001",  # 本地Dify
    "https://app.dify.ai"
]

# 配置日志
def setup_logging():
    """设置日志配置"""
    if not os.path.exists('logs'):
        os.makedirs('logs')
    
    # 创建日志格式
    formatter = logging.Formatter(
        '%(asctime)s %(levelname)s %(name)s: %(message)s'
    )
    
    # 文件日志处理器
    file_handler = logging.FileHandler('logs/app.log', encoding='utf-8')
    file_handler.setFormatter(formatter)
    file_handler.setLevel(logging.INFO)
    
    # 错误日志处理器
    error_handler = logging.FileHandler('logs/error.log', encoding='utf-8')
    error_handler.setFormatter(formatter)
    error_handler.setLevel(logging.ERROR)
    
    # 控制台日志处理器
    console_handler = logging.StreamHandler()
    console_handler.setFormatter(formatter)
    console_handler.setLevel(logging.INFO)
    
    # 配置应用日志
    app.logger.addHandler(file_handler)
    app.logger.addHandler(error_handler)
    app.logger.addHandler(console_handler)
    app.logger.setLevel(logging.INFO)
    
    return app.logger

# 初始化日志
logger = setup_logging()

# 初始化图片提取器
extractor = ImageExtractor()


def allowed_file(filename):
    """检查文件是否被允许"""
    return '.' in filename and \\
           filename.rsplit('.', 1)[1].lower() in app.config['ALLOWED_EXTENSIONS']


def create_response(success=True, data=None, error=None, message=None):
    """创建统一格式的响应"""
    response = {
        'success': success,
        'timestamp': datetime.now().isoformat()
    }
    
    if success:
        if data:
            # 确保数据可以被JSON序列化
            serializable_data = make_json_serializable(data)
            response['data'] = serializable_data
        if message:
            response['message'] = message
    else:
        if error:
            response['error'] = error
        if message:
            response['message'] = message
    
    # 手动序列化为JSON字符串，然后创建Response对象
    json_str = json.dumps(response, ensure_ascii=False, indent=2)
    return Response(json_str, mimetype='application/json')


def get_full_url(url_or_path, referer=None):
    """
    将相对URL转换为完整URL
    
    Args:
        url_or_path (str): URL或路径
        referer (str): 引用页面URL
        
    Returns:
        str: 完整的URL
    """
    if not url_or_path:
        return None
    
    # 如果已经是完整URL，直接返回
    if url_or_path.startswith(('http://', 'https://')):
        return url_or_path
    
    # 处理相对路径
    logger.info(f"尝试转换相对路径: {url_or_path}")
    
    # 尝试从请求头中获取Origin或Referer
    base_url = None
    
    # 1. 尝试从请求头获取
    if request:
        origin = request.headers.get('Origin')
        referer_header = request.headers.get('Referer')
        
        if origin:
            base_url = origin
        elif referer_header:
            base_url = referer_header.split('/')[0] + '//' + referer_header.split('/')[2]
    
    # 2. 尝试预定义的Dify URL
    if not base_url:
        for dify_url in DIFY_BASE_URLS:
            test_url = urljoin(dify_url, url_or_path)
            try:
                # 发送HEAD请求测试URL是否可访问
                response = requests.head(test_url, timeout=5, allow_redirects=True)
                if response.status_code == 200:
                    base_url = dify_url
                    logger.info(f"找到可用的Dify URL: {dify_url}")
                    break
            except:
                continue
    
    # 3. 如果还是没有，使用第一个预定义URL
    if not base_url:
        base_url = DIFY_BASE_URLS[0]
        logger.warning(f"无法确定基础URL，使用默认值: {base_url}")
    
    full_url = urljoin(base_url, url_or_path)
    logger.info(f"转换后的完整URL: {full_url}")
    
    return full_url


def download_file_from_url(url, filename=None):
    """
    从URL下载文件，支持重试和多种URL格式
    
    Args:
        url (str): 文件URL
        filename (str): 保存的文件名
        
    Returns:
        str: 下载文件的本地路径
    """
    try:
        # 如果没有提供文件名，从URL中提取
        if not filename:
            filename = url.split('/')[-1]
            if '?' in filename:
                filename = filename.split('?')[0]
        
        # 创建临时文件
        temp_dir = tempfile.gettempdir()
        temp_filename = f"{uuid.uuid4()}_{secure_filename(filename)}"
        temp_path = os.path.join(temp_dir, temp_filename)
        
        logger.info(f"开始下载文件: {url}")
        
        # 下载文件，支持重试
        session = requests.Session()
        session.headers.update({
            'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/91.0.4472.124 Safari/537.36'
        })
        
        response = session.get(url, timeout=30, stream=True)
        response.raise_for_status()
        
        # 保存文件
        with open(temp_path, 'wb') as f:
            for chunk in response.iter_content(chunk_size=8192):
                f.write(chunk)
        
        # 验证文件大小
        file_size = os.path.getsize(temp_path)
        logger.info(f"文件下载完成: {temp_path}, 大小: {file_size} bytes")
        
        return temp_path
        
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
            'version': '1.1.0',
            'timestamp': datetime.now().isoformat(),
            'features': [
                'Dify文件对象支持',
                '相对URL处理',
                '多Dify平台兼容',
                '自动URL发现'
            ]
        }
    )


@app.route('/extract', methods=['POST'])
def extract_image_info():
    """
    提取图片信息的主要接口
    支持多种输入格式：
    1. 直接文件上传 (multipart/form-data)
    2. Dify文件对象 (JSON)
    3. 文件URL
    """
    temp_file_path = None
    
    try:
        # 方式1：检查是否是Dify文件对象
        if request.is_json:
            json_data = request.get_json()
            logger.info(f"收到JSON请求: {json_data}")
            
            if 'pic' in json_data:
                pic_data = json_data['pic']
                filename = pic_data.get('filename', 'image.jpg')
                file_url = None
                
                # 优先尝试url字段
                if 'url' in pic_data and pic_data['url']:
                    raw_url = pic_data['url']
                    file_url = get_full_url(raw_url)
                    logger.info(f"使用url字段: {file_url}")
                
                # 其次尝试remote_url字段
                elif 'remote_url' in pic_data and pic_data['remote_url']:
                    raw_url = pic_data['remote_url']
                    file_url = get_full_url(raw_url)
                    logger.info(f"使用remote_url字段: {file_url}")
                
                if not file_url:
                    return create_response(
                        success=False,
                        error='INVALID_DIFY_FORMAT',
                        message='Dify文件对象中未找到有效的文件URL'
                    ), 400
                
                # 下载文件
                temp_file_path = download_file_from_url(file_url, filename)
            
            else:
                return create_response(
                    success=False,
                    error='NO_PIC_DATA',
                    message='JSON请求中未找到pic字段'
                ), 400
        
        # 方式2：传统的文件上传
        elif 'image' in request.files:
            file = request.files['image']
            
            if file.filename == '':
                return create_response(
                    success=False,
                    error='EMPTY_FILENAME',
                    message='文件名为空'
                ), 400
            
            # 检查文件格式是否支持
            if not allowed_file(file.filename):
                return create_response(
                    success=False,
                    error='INVALID_FILE',
                    message=f'不支持的文件格式，支持的格式：{", ".join(app.config["ALLOWED_EXTENSIONS"])}'
                ), 400
            
            # 创建临时文件
            temp_dir = tempfile.gettempdir()
            temp_filename = f"{uuid.uuid4()}_{secure_filename(file.filename)}"
            temp_file_path = os.path.join(temp_dir, temp_filename)
            
            # 保存上传的文件到临时位置
            file.save(temp_file_path)
            logger.info(f"文件已保存到临时路径: {temp_file_path}")
        
        # 方式3：检查是否是URL参数
        elif request.form.get('image_url'):
            image_url = request.form.get('image_url')
            temp_file_path = download_file_from_url(image_url)
        
        else:
            return create_response(
                success=False,
                error='MISSING_FILE',
                message='未找到图片文件。请提供以下之一：\\n1. 上传image文件\\n2. 传递包含pic的JSON对象\\n3. 提供image_url参数'
            ), 400
        
        # 验证文件是否存在
        if not temp_file_path or not os.path.exists(temp_file_path):
            return create_response(
                success=False,
                error='FILE_NOT_FOUND',
                message='文件处理失败，临时文件不存在'
            ), 500
        
        # 验证文件大小
        file_size = os.path.getsize(temp_file_path)
        if file_size == 0:
            return create_response(
                success=False,
                error='EMPTY_FILE',
                message='下载的文件为空'
            ), 400
        
        # 提取图片信息
        logger.info(f"开始提取图片信息: {temp_file_path}")
        image_info = extractor.extract_all_info(temp_file_path)
        
        # 记录访问日志
        client_ip = request.environ.get('HTTP_X_FORWARDED_FOR', request.environ.get('REMOTE_ADDR', 'unknown'))
        logger.info(f"成功处理图片，客户端IP: {client_ip}, 文件大小: {file_size} bytes")
        
        # 返回结果
        return create_response(
            success=True,
            data=image_info,
            message='图片信息提取成功'
        )
        
    except requests.exceptions.RequestException as e:
        logger.error(f"网络请求错误: {str(e)}")
        return create_response(
            success=False,
            error='NETWORK_ERROR',
            message=f'下载文件时发生网络错误: {str(e)}'
        ), 500
        
    except FileNotFoundError as e:
        logger.error(f"文件未找到: {str(e)}")
        return create_response(
            success=False,
            error='FILE_NOT_FOUND',
            message='处理文件时发生错误'
        ), 500
        
    except ValueError as e:
        logger.error(f"文件格式错误: {str(e)}")
        return create_response(
            success=False,
            error='INVALID_FILE',
            message=str(e)
        ), 400
        
    except Exception as e:
        logger.error(f"处理图片时发生错误: {str(e)}", exc_info=True)
        return create_response(
            success=False,
            error='PROCESSING_ERROR',
            message='处理图片时发生内部错误'
        ), 500
        
    finally:
        # 清理临时文件
        if temp_file_path and os.path.exists(temp_file_path):
            try:
                os.remove(temp_file_path)
                logger.info(f"临时文件已清理: {temp_file_path}")
            except Exception as e:
                logger.warning(f"清理临时文件失败: {str(e)}")


@app.route('/extract_dify', methods=['POST'])
def extract_dify_image():
    """
    专门处理Dify文件对象的接口
    """
    return extract_image_info()


@app.route('/test_dify_url', methods=['POST'])
def test_dify_url():
    """
    测试Dify URL是否可访问
    """
    try:
        json_data = request.get_json()
        if not json_data or 'url' not in json_data:
            return create_response(
                success=False,
                error='MISSING_URL',
                message='请提供要测试的URL'
            ), 400
        
        url = json_data['url']
        full_url = get_full_url(url)
        
        # 测试URL可访问性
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
            message=f'测试URL时发生错误: {str(e)}'
        ), 500


@app.route('/info', methods=['GET'])
def get_api_info():
    """获取API信息"""
    return create_response(
        success=True,
        message='图片信息提取API',
        data={
            'name': '图片信息提取API',
            'version': '1.1.0',
            'description': '提取图片的EXIF信息，包括拍摄时间和GPS位置',
            'supported_formats': {
                'file_upload': ['multipart/form-data'],
                'dify_object': ['application/json'],
                'url_upload': ['application/x-www-form-urlencoded']
            },
            'dify_support': {
                'relative_urls': True,
                'auto_discovery': True,
                'multiple_platforms': True,
                'test_endpoint': '/test_dify_url'
            },
            'endpoints': {
                'health': {
                    'method': 'GET',
                    'path': '/health',
                    'description': '健康检查'
                },
                'extract': {
                    'method': 'POST',
                    'path': '/extract',
                    'description': '提取图片信息（支持多种格式）',
                    'formats': [
                        '文件上传: image file',
                        'Dify对象: {"pic": {...}}',
                        'URL参数: image_url=http://...'
                    ]
                },
                'extract_dify': {
                    'method': 'POST',
                    'path': '/extract_dify',
                    'description': '专门处理Dify文件对象'
                },
                'test_dify_url': {
                    'method': 'POST',
                    'path': '/test_dify_url',
                    'description': '测试Dify URL是否可访问'
                },
                'info': {
                    'method': 'GET',
                    'path': '/info',
                    'description': 'API信息'
                }
            }
        }
    )


@app.errorhandler(404)
def not_found(error):
    """404错误处理"""
    return create_response(
        success=False,
        error='NOT_FOUND',
        message='请求的资源不存在'
    ), 404


@app.errorhandler(405)
def method_not_allowed(error):
    """405错误处理"""
    return create_response(
        success=False,
        error='METHOD_NOT_ALLOWED',
        message='请求方法不被允许'
    ), 405


@app.errorhandler(500)
def internal_error(error):
    """500错误处理"""
    logger.error(f"服务器内部错误: {str(error)}", exc_info=True)
    return create_response(
        success=False,
        error='INTERNAL_ERROR',
        message='服务器内部错误'
    ), 500


@app.before_request
def log_request_info():
    """记录请求信息"""
    client_ip = request.environ.get('HTTP_X_FORWARDED_FOR', request.environ.get('REMOTE_ADDR', 'unknown'))
    content_type = request.headers.get('Content-Type', 'unknown')
    user_agent = request.headers.get('User-Agent', 'unknown')
    
    logger.info(f"收到请求: {request.method} {request.path} [{content_type}] 来自: {client_ip}")
    logger.debug(f"User-Agent: {user_agent}")


@app.after_request
def log_response_info(response):
    """记录响应信息"""
    client_ip = request.environ.get('HTTP_X_FORWARDED_FOR', request.environ.get('REMOTE_ADDR', 'unknown'))
    logger.info(f"响应返回: {response.status_code} 给: {client_ip}")
    return response


def main():
    """主函数"""
    try:
        # 确保必要的目录存在
        os.makedirs('logs', exist_ok=True)
        os.makedirs('uploads', exist_ok=True)
        
        logger.info("图片信息提取服务启动中...")
        logger.info(f"服务地址: http://{app.config['HOST']}:{app.config['PORT']}")
        logger.info(f"最大文件大小: {app.config['MAX_CONTENT_LENGTH'] // (1024*1024)}MB")
        logger.info(f"支持的文件格式: {', '.join(app.config['ALLOWED_EXTENSIONS'])}")
        logger.info("支持多种输入格式：")
        logger.info("  1. 直接文件上传 (multipart/form-data)")
        logger.info("  2. Dify文件对象 (JSON) - 支持相对URL")
        logger.info("  3. 文件URL")
        logger.info("Dify URL处理特性：")
        logger.info("  - 自动发现Dify平台URL")
        logger.info("  - 支持相对路径转换")
        logger.info("  - 多平台兼容")
        logger.info("  - URL可访问性测试")
        
        # 启动Flask应用
        app.run(
            host=app.config['HOST'],
            port=app.config['PORT'],
            debug=app.config['DEBUG'],
            threaded=True
        )
        
    except Exception as e:
        logger.error(f"启动服务失败: {str(e)}", exc_info=True)
        sys.exit(1)


if __name__ == '__main__':
    main()
EOFF
    
    if [ $? -eq 0 ]; then
        log_success "Dify相对URL处理逻辑修复完成"
    else
        log_error "Dify相对URL处理逻辑修复失败"
        return 1
    fi
}

# 检查是否需要安装额外的依赖
check_dependencies() {
    log_info "检查依赖包..."
    
    cd "$APP_DIR"
    source "$APP_DIR/image_extractor_env/bin/activate"
    
    # 检查requests是否已安装
    python -c "import requests" 2>/dev/null
    if [ $? -ne 0 ]; then
        log_info "安装requests包..."
        pip install requests
        log_success "requests包安装完成"
    else
        log_success "requests包已存在"
    fi
    
    # 检查urllib.parse是否可用（Python 3标准库）
    python -c "from urllib.parse import urljoin" 2>/dev/null
    if [ $? -ne 0 ]; then
        log_warning "urllib.parse不可用，可能影响URL处理"
    else
        log_success "urllib.parse可用"
    fi
}

# 重启服务
restart_service() {
    log_info "重启服务..."
    
    cd "$APP_DIR"
    
    # 停止现有服务
    pkill -f "python.*app.py" 2>/dev/null || true
    sleep 3
    
    # 激活虚拟环境
    source "$APP_DIR/image_extractor_env/bin/activate"
    
    # 启动服务
    nohup python app.py > logs/app.log 2>&1 &
    local pid=$!
    
    echo $pid > app.pid
    
    log_success "服务启动完成，PID: $pid"
    
    # 等待启动
    sleep 5
    
    # 测试健康检查
    response=$(curl -s http://localhost:5000/health 2>/dev/null || echo "")
    
    if [[ -n "$response" ]]; then
        log_success "服务健康检查通过"
        echo "健康检查响应:"
        echo "$response" | head -20
    else
        log_warning "服务健康检查失败，查看日志..."
        if [[ -f "logs/app.log" ]]; then
            echo "最近日志:"
            tail -10 logs/app.log
        fi
    fi
}

# 测试Dify相对URL
test_dify_relative_url() {
    log_info "测试Dify相对URL处理..."
    
    # 创建测试JSON数据
    test_json='{
        "url": "/files/33333b03-1396-4fed-a520-e874a4782730/file-preview?timestamp=1764870269&nonce=093c14ac7b3f65917aa684fc2ee6d77e&sign=n98lkqzcOGAN2kSvLdhZGOMYPl4FtarbUGXXxJRVkf0%3D"
    }'
    
    # 测试URL转换
    response=$(curl -s -X POST \\
        -H "Content-Type: application/json" \\
        -d "$test_json" \\
        http://localhost:5000/test_dify_url 2>/dev/null || echo "")
    
    if [[ -n "$response" ]]; then
        log_success "Dify相对URL测试成功"
        echo "URL转换测试结果:"
        echo "$response"
    else
        log_warning "Dify相对URL测试失败"
    fi
}

# 主函数
main() {
    echo
    echo "========================================"
    echo "修复Dify相对URL处理问题"
    echo "========================================"
    echo
    
    # 进入项目目录
    cd "$APP_DIR"
    
    # 1. 检查依赖
    check_dependencies
    
    echo
    
    # 2. 修复相对URL处理逻辑
    fix_dify_relative_url
    
    echo
    
    # 3. 重启服务
    restart_service
    
    echo
    
    # 4. 测试相对URL处理
    test_dify_relative_url
    
    echo
    echo "========================================"
    log_success "Dify相对URL处理修复完成！"
    echo
    echo "修复内容："
    echo "1. ✅ 支持Dify相对URL路径"
    echo "2. ✅ 自动URL发现和转换"
    echo "3. ✅ 多Dify平台兼容性"
    echo "4. ✅ URL可访问性测试"
    echo "5. ✅ 增强的错误处理和日志"
    echo "6. ✅ 智能基础URL检测"
    echo
    echo "新增功能："
    echo "• URL转换：/files/xxx → https://dify-platform.com/files/xxx"
    echo "• 自动发现：自动测试多个Dify平台URL"
    echo "• 兼容性：支持不同部署方式的Dify"
    echo "• 测试接口：/test_dify_url 用于调试"
    echo
    echo "现在在Dify中的配置保持不变："
    echo "1. HTTP方法：POST"
    echo "2. URL：http://60.205.165.40:5000/extract"
    echo "3. Content-Type：application/json"
    echo "4. 请求体：传递完整的Dify文件对象"
    echo
    echo "API现在能正确处理："
    echo "• 相对路径：/files/xxx/file-preview?..."
    echo "• 完整URL：https://dify.xxx/files/xxx"
    echo "• 多种Dify部署环境"
    echo "========================================"
}

# 执行主函数
main "$@"
'''

# 保存脚本
with open('/tmp/fix_dify_relative_url.sh', 'w', encoding='utf-8') as f:
    f.write(script_content)

print("✓ 已创建Dify相对URL处理修复脚本")
print(f"📁 脚本路径: /tmp/fix_dify_relative_url.sh")
print("\n🚀 在服务器上执行以下命令：")
print("cat /tmp/fix_dify_relative_url.sh > fix_dify_relative_url.sh")
print("chmod +x fix_dify_relative_url.sh")
print("./fix_dify_relative_url.sh")

# 同时创建一个简单的测试脚本
test_script = '''#!/bin/bash
# 测试Dify相对URL处理

echo "测试Dify相对URL处理..."

# 测试URL转换
test_json='{
    "url": "/files/33333b03-1396-4fed-a520-e874a4782730/file-preview?timestamp=1764870269&nonce=093c14ac7b3f65917aa684fc2ee6d77e&sign=n98lkqzcOGAN2kSvLdhZGOMYPl4FtarbUGXXxJRVkf0%3D"
}'

curl -s -X POST \\
    -H "Content-Type: application/json" \\
    -d "$test_json" \\
    http://60.205.165.40:5000/test_dify_url
'''

with open('/tmp/test_dify_url.sh', 'w', encoding='utf-8') as f:
    f.write(test_script)

print("\n📋 测试脚本也已创建：")
print("cat /tmp/test_dify_url.sh > test_dify_url.sh")
print("chmod +x test_dify_url.sh")
print("./test_dify_url.sh")
