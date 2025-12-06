#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
修复Dify URL文件对象处理的脚本
处理Dify传递的只有URL字段的文件对象
"""

script_content = '''#!/bin/bash
# -*- coding: utf-8 -*-
# 修复Dify URL文件对象处理脚本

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

# 修复app.py以正确处理Dify URL文件对象
fix_dify_url_only() {
    log_info "修复Dify URL文件对象处理逻辑..."
    
    cat > "$APP_DIR/app.py" << 'EOFF'
#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
图片信息提取API服务
提供RESTful API接口用于提取图片的EXIF信息
正确处理Dify平台的URL文件对象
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
from werkzeug.exceptions import RequestEntityTooLarge
import uuid
import io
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


def build_full_dify_url(relative_url, origin=None):
    """
    构建完整的Dify URL
    
    Args:
        relative_url (str): 相对URL
        origin (str): 请求头中的Origin
        
    Returns:
        str: 完整的URL
    """
    # 尝试从请求头获取Origin
    base_urls = []
    
    if origin:
        base_urls.append(origin)
    
    # 添加常见的Dify基础URL
    base_urls.extend([
        'https://api.dify.ai',
        'https://cloud.dify.ai', 
        'https://app.dify.ai',
        'http://localhost:5001'  # 本地Dify
    ])
    
    logger.info(f"尝试构建完整URL，相对路径: {relative_url}")
    
    for base_url in base_urls:
        full_url = base_url + relative_url
        try:
            logger.info(f"测试URL: {full_url}")
            response = requests.head(full_url, timeout=10, allow_redirects=True)
            if response.status_code == 200:
                logger.info(f"找到可用的URL: {full_url}")
                return full_url
        except Exception as e:
            logger.debug(f"URL测试失败: {full_url}, 错误: {str(e)}")
            continue
    
    # 如果都失败了，返回第一个
    default_url = base_urls[0] + relative_url
    logger.warning(f"无法找到可用的URL，使用默认值: {default_url}")
    return default_url


def download_file_from_dify_url(dify_data):
    """
    从Dify URL下载文件
    
    Args:
        dify_data (dict): Dify文件对象数据
        
    Returns:
        tuple: (file_path, filename)
    """
    try:
        filename = dify_data.get('filename', 'image.jpg')
        mime_type = dify_data.get('mime_type', '')
        size = dify_data.get('size', 0)
        transfer_method = dify_data.get('transfer_method', 'local_file')
        
        logger.info(f"文件信息: {filename}, 类型: {mime_type}, 大小: {size}, 传输方式: {transfer_method}")
        
        # 检查MIME类型
        if not mime_type.startswith('image/'):
            raise ValueError(f"不是有效的图片文件: {mime_type}")
        
        # 获取URL
        file_url = None
        if 'url' in dify_data and dify_data['url']:
            file_url = dify_data['url']
        elif 'remote_url' in dify_data and dify_data['remote_url']:
            file_url = dify_data['remote_url']
        
        if not file_url:
            raise ValueError("Dify文件对象中未找到URL")
        
        # 如果是相对URL，构建完整URL
        if file_url.startswith('/'):
            origin = request.headers.get('Origin') if request else None
            file_url = build_full_dify_url(file_url, origin)
        
        logger.info(f"开始下载文件: {file_url}")
        
        # 下载文件
        session = requests.Session()
        session.headers.update({
            'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/91.0.4472.124 Safari/537.36',
            'Accept': 'image/*,*/*;q=0.8'
        })
        
        response = session.get(file_url, timeout=30, stream=True)
        response.raise_for_status()
        
        # 检查响应类型
        content_type = response.headers.get('Content-Type', '')
        if not content_type.startswith('image/'):
            logger.warning(f"响应不是图片类型: {content_type}")
        
        # 创建临时文件
        temp_dir = tempfile.gettempdir()
        temp_filename = f"{uuid.uuid4()}_{secure_filename(filename)}"
        temp_path = os.path.join(temp_dir, temp_filename)
        
        # 保存文件
        with open(temp_path, 'wb') as f:
            for chunk in response.iter_content(chunk_size=8192):
                f.write(chunk)
        
        # 验证文件大小
        actual_size = os.path.getsize(temp_path)
        logger.info(f"文件下载完成: {temp_path}, 实际大小: {actual_size} bytes")
        
        if actual_size == 0:
            raise ValueError("下载的文件为空")
        
        return temp_path, filename
        
    except Exception as e:
        logger.error(f"从Dify URL下载文件失败: {str(e)}")
        raise


def process_dify_file_object(dify_data):
    """
    处理Dify文件对象
    专门处理只有URL的文件对象
    
    Args:
        dify_data (dict): Dify文件对象数据
        
    Returns:
        tuple: (file_path, filename)
    """
    try:
        logger.info(f"处理Dify文件对象: {dify_data}")
        
        # 检查文件类型
        if dify_data.get('type') != 'image':
            raise ValueError(f"不支持的文件类型: {dify_data.get('type')}")
        
        # 检查transfer_method
        transfer_method = dify_data.get('transfer_method', 'local_file')
        logger.info(f"传输方式: {transfer_method}")
        
        # 优先尝试从URL下载
        try:
            return download_file_from_dify_url(dify_data)
        except Exception as e:
            logger.error(f"URL下载失败: {str(e)}")
            
            # 如果有base64数据，尝试使用
            if 'data' in dify_data:
                logger.info("尝试使用base64数据")
                file_data = base64.b64decode(dify_data['data'])
                
                temp_dir = tempfile.gettempdir()
                temp_filename = f"{uuid.uuid4()}_{secure_filename(dify_data.get('filename', 'image.jpg'))}"
                temp_path = os.path.join(temp_dir, temp_filename)
                
                with open(temp_path, 'wb') as f:
                    f.write(file_data)
                
                logger.info(f"从base64数据创建文件: {temp_path}")
                return temp_path, dify_data.get('filename', 'image.jpg')
            
            raise ValueError("无法获取文件数据，URL下载失败且没有base64数据")
            
    except Exception as e:
        logger.error(f"处理Dify文件对象失败: {str(e)}")
        raise


@app.route('/health', methods=['GET'])
def health_check():
    """健康检查接口"""
    return create_response(
        success=True,
        message='服务运行正常',
        data={
            'status': 'healthy',
            'version': '1.3.0',
            'timestamp': datetime.now().isoformat(),
            'features': [
                'Dify URL文件对象支持',
                '相对URL自动转换',
                '多Dify平台兼容',
                '智能URL发现',
                '增强的错误处理'
            ]
        }
    )


@app.route('/extract', methods=['POST'])
def extract_image_info():
    """
    提取图片信息的主要接口
    专门处理Dify的URL文件对象
    """
    temp_file_path = None
    
    try:
        # 方式1：检查是否是Dify文件对象
        if request.is_json:
            json_data = request.get_json()
            logger.info(f"收到JSON请求，数据键: {list(json_data.keys()) if json_data else 'None'}")
            
            # 检查是否包含pic字段
            if 'pic' in json_data:
                pic_data = json_data['pic']
                logger.info(f"找到pic字段: {json.dumps(pic_data, ensure_ascii=False, indent=2)}")
                
                # 处理Dify文件对象
                temp_file_path, filename = process_dify_file_object(pic_data)
                
            else:
                return create_response(
                    success=False,
                    error='INVALID_DIFY_FORMAT',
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
            
            # 保存上传的文件
            temp_dir = tempfile.gettempdir()
            temp_filename = f"{uuid.uuid4()}_{secure_filename(file.filename)}"
            temp_file_path = os.path.join(temp_dir, temp_filename)
            file.save(temp_file_path)
            filename = file.filename
            
        # 方式3：检查是否是base64数据
        elif request.form.get('image_data') and request.form.get('filename'):
            try:
                image_data = request.form.get('image_data')
                filename = request.form.get('filename')
                
                # 解码base64
                file_data = base64.b64decode(image_data)
                
                # 创建临时文件
                temp_dir = tempfile.gettempdir()
                temp_filename = f"{uuid.uuid4()}_{secure_filename(filename)}"
                temp_file_path = os.path.join(temp_dir, temp_filename)
                
                # 写入文件
                with open(temp_file_path, 'wb') as f:
                    f.write(file_data)
                
                logger.info(f"从base64数据创建文件: {temp_file_path}")
                
            except Exception as e:
                return create_response(
                    success=False,
                    error='BASE64_ERROR',
                    message=f'处理base64数据失败: {str(e)}'
                ), 400
        
        # 方式4：检查是否是URL参数
        elif request.form.get('image_url'):
            image_url = request.form.get('image_url')
            filename = request.form.get('filename', image_url.split('/')[-1])
            
            logger.info(f"从URL下载文件: {image_url}")
            
            try:
                response = requests.get(image_url, timeout=30, stream=True)
                response.raise_for_status()
                
                # 创建临时文件
                temp_dir = tempfile.gettempdir()
                temp_filename = f"{uuid.uuid4()}_{secure_filename(filename)}"
                temp_file_path = os.path.join(temp_dir, temp_filename)
                
                # 保存文件
                with open(temp_file_path, 'wb') as f:
                    for chunk in response.iter_content(chunk_size=8192):
                        f.write(chunk)
                
                logger.info(f"从URL下载完成: {temp_file_path}")
                
            except Exception as e:
                return create_response(
                    success=False,
                    error='URL_DOWNLOAD_ERROR',
                    message=f'从URL下载文件失败: {str(e)}'
                ), 400
        
        else:
            return create_response(
                success=False,
                error='MISSING_FILE',
                message='未找到图片文件。请提供以下之一：\\n1. 上传image文件\\n2. 传递包含pic的JSON对象\\n3. 传递image_data和filename参数\\n4. 提供image_url参数'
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
                message='处理后的文件为空'
            ), 400
        
        # 验证文件格式
        try:
            from PIL import Image
            with Image.open(temp_file_path) as img:
                img.verify()  # 验证图片文件
            logger.info("图片文件验证通过")
        except Exception as e:
            return create_response(
                success=False,
                error='INVALID_IMAGE',
                message=f'不是有效的图片文件: {str(e)}'
            ), 400
        
        # 提取图片信息
        logger.info(f"开始提取图片信息: {temp_file_path}")
        image_info = extractor.extract_all_info(temp_file_path)
        
        # 记录访问日志
        client_ip = request.environ.get('HTTP_X_FORWARDED_FOR', request.environ.get('REMOTE_ADDR', 'unknown'))
        logger.info(f"成功处理图片，客户端IP: {client_ip}, 文件: {filename}, 大小: {file_size} bytes")
        
        # 返回结果
        return create_response(
            success=True,
            data=image_info,
            message='图片信息提取成功'
        )
        
    except Exception as e:
        logger.error(f"处理图片时发生错误: {str(e)}", exc_info=True)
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
        origin = request.headers.get('Origin')
        
        # 如果是相对URL，构建完整URL
        if url.startswith('/'):
            full_url = build_full_dify_url(url, origin)
        else:
            full_url = url
        
        # 测试URL可访问性
        try:
            response = requests.head(full_url, timeout=10, allow_redirects=True)
            status_code = response.status_code
            content_type = response.headers.get('Content-Type', 'unknown')
            content_length = response.headers.get('Content-Length', 'unknown')
            
            return create_response(
                success=True,
                message='URL测试完成',
                data={
                    'original_url': url,
                    'full_url': full_url,
                    'status_code': status_code,
                    'content_type': content_type,
                    'content_length': content_length,
                    'accessible': status_code == 200
                }
            )
        except Exception as e:
            return create_response(
                success=False,
                error='TEST_ERROR',
                message=f'测试URL时发生错误: {str(e)}',
                data={
                    'original_url': url,
                    'full_url': full_url,
                    'error': str(e)
                }
            )
        
    except Exception as e:
        return create_response(
            success=False,
            error='TEST_ERROR',
            message=f'测试URL时发生错误: {str(e)}'
        ), 500


@app.route('/debug', methods=['POST'])
def debug_request():
    """
    调试接口，显示接收到的请求信息
    """
    try:
        debug_info = {
            'method': request.method,
            'content_type': request.content_type,
            'is_json': request.is_json,
            'files': list(request.files.keys()),
            'form_data': dict(request.form),
            'json_data': request.get_json() if request.is_json else None,
            'headers': dict(request.headers)
        }
        
        return create_response(
            success=True,
            message='请求调试信息',
            data=debug_info
        )
        
    except Exception as e:
        return create_response(
            success=False,
            error='DEBUG_ERROR',
            message=f'调试失败: {str(e)}'
        ), 500


@app.route('/info', methods=['GET'])
def get_api_info():
    """获取API信息"""
    return create_response(
        success=True,
        message='图片信息提取API',
        data={
            'name': '图片信息提取API',
            'version': '1.3.0',
            'description': '提取图片的EXIF信息，包括拍摄时间和GPS位置',
            'supported_formats': {
                'file_upload': ['multipart/form-data'],
                'dify_url_object': ['application/json'],
                'base64_data': ['application/x-www-form-urlencoded'],
                'url_upload': ['application/x-www-form-urlencoded']
            },
            'dify_support': {
                'url_objects': True,
                'relative_urls': True,
                'auto_discovery': True,
                'multiple_platforms': True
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
                    'description': '提取图片信息（支持Dify URL对象）',
                    'formats': [
                        'Dify URL对象: {"pic": {...}}',
                        '文件上传: image file',
                        'Base64数据: image_data=..., filename=...',
                        'URL参数: image_url=http://...'
                    ]
                },
                'test_dify_url': {
                    'method': 'POST',
                    'path': '/test_dify_url',
                    'description': '测试Dify URL是否可访问'
                },
                'debug': {
                    'method': 'POST',
                    'path': '/debug',
                    'description': '调试请求信息'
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
    content_type = request.content_type
    content_length = request.content_length
    
    logger.info(f"收到请求: {request.method} {request.path}")
    logger.info(f"Content-Type: {content_type}, Content-Length: {content_length}")
    logger.info(f"客户端IP: {client_ip}")
    
    if content_type:
        if content_type.startswith('multipart/form-data'):
            logger.info(f"上传的文件字段: {list(request.files.keys())}")
        elif content_type == 'application/json':
            json_data = request.get_json()
            if json_data:
                logger.info(f"JSON请求体键: {list(json_data.keys())}")
                if 'pic' in json_data:
                    pic_data = json_data['pic']
                    logger.info(f"pic对象键: {list(pic_data.keys())}")
                    logger.info(f"pic文件名: {pic_data.get('filename', 'N/A')}")
                    logger.info(f"pic URL: {pic_data.get('url', 'N/A')}")
        elif content_type == 'application/x-www-form-urlencoded':
            logger.info(f"表单字段: {list(request.form.keys())}")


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
        logger.info("  1. Dify URL文件对象 (JSON)")
        logger.info("  2. 直接文件上传 (multipart/form-data)")
        logger.info("  3. Base64编码数据")
        logger.info("  4. URL文件下载")
        logger.info("Dify URL处理特性：")
        logger.info("  - 相对URL自动转换")
        logger.info("  - 多平台智能发现")
        logger.info("  - 请求头Origin识别")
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
        log_success "Dify URL文件对象处理逻辑修复完成"
    else
        log_error "Dify URL文件对象处理逻辑修复失败"
        return 1
    fi
}

# 检查是否需要安装额外的依赖
check_dependencies() {
    log_info "检查依赖包..."
    
    cd "$APP_DIR"
    source "$APP_DIR/image_extractor_env/bin/activate"
    
    # 检查PIL是否已安装
    python -c "from PIL import Image" 2>/dev/null
    if [ $? -ne 0 ]; then
        log_info "安装Pillow包..."
        pip install Pillow
        log_success "Pillow包安装完成"
    else
        log_success "Pillow包已存在"
    fi
    
    # 检查requests是否已安装
    python -c "import requests" 2>/dev/null
    if [ $? -ne 0 ]; then
        log_info "安装requests包..."
        pip install requests
        log_success "requests包安装完成"
    else
        log_success "requests包已存在"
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

# 测试Dify URL处理
test_dify_url_processing() {
    log_info "测试Dify URL处理..."
    
    # 使用您提供的实际数据测试
    test_data='{
        "pic": {
            "dify_model_identity": "__dify__file__",
            "id": null,
            "tenant_id": "113bd31e-1e5b-47df-95e2-c1013ae008f7",
            "type": "image",
            "transfer_method": "local_file",
            "remote_url": "/files/c159da49-67ce-4f96-9bdf-890ec6c12ed0/file-preview?timestamp=1764872047&nonce=853a2201b71749115a70114ad2899bdb&sign=uhe3zWMJvCtkxC2x6RimkY_yaSMQHGZd3n0Yw6k_k2E%3D",
            "related_id": "c159da49-67ce-4f96-9bdf-890ec6c12ed0",
            "filename": "微信图片_20251205020545_123_228.jpg",
            "extension": ".jpg",
            "mime_type": "image/jpeg",
            "size": 8729646,
            "url": "/files/c159da49-67ce-4f96-9bdf-890ec6c12ed0/file-preview?timestamp=1764872048&nonce=b54187d0cc3c747e06df4371fbac6af2&sign=Phd-HnEMFUm-6G6M0tWP7ECdyNorpBqQDRUnUtn2rbs%3D"
        }
    }'
    
    # 测试调试接口
    response=$(curl -s -X POST \\
        -H "Content-Type: application/json" \\
        -d "$test_data" \\
        http://localhost:5000/debug 2>/dev/null || echo "")
    
    if [[ -n "$response" ]]; then
        log_success "调试接口测试成功"
        echo "调试信息:"
        echo "$response" | head -30
    else
        log_warning "调试接口测试失败"
    fi
    
    echo
    log_info "测试URL转换..."
    
    # 提取URL进行测试
    url_test='{"url": "/files/c159da49-67ce-4f96-9bdf-890ec6c12ed0/file-preview?timestamp=1764872048&nonce=b54187d0cc3c747e06df4371fbac6af2&sign=Phd-HnEMFUm-6G6M0tWP7ECdyNorpBqQDRUnUtn2rbs%3D"}'
    
    url_response=$(curl -s -X POST \\
        -H "Content-Type: application/json" \\
        -d "$url_test" \\
        http://localhost:5000/test_dify_url 2>/dev/null || echo "")
    
    if [[ -n "$url_response" ]]; then
        log_success "URL转换测试完成"
        echo "URL转换结果:"
        echo "$url_response"
    else
        log_warning "URL转换测试失败"
    fi
}

# 主函数
main() {
    echo
    echo "========================================"
    echo "修复Dify URL文件对象处理问题"
    echo "========================================"
    echo
    
    # 进入项目目录
    cd "$APP_DIR"
    
    # 1. 检查依赖
    check_dependencies
    
    echo
    
    # 2. 修复Dify URL文件对象处理逻辑
    fix_dify_url_only
    
    echo
    
    # 3. 重启服务
    restart_service
    
    echo
    
    # 4. 测试Dify URL处理
    test_dify_url_processing
    
    echo
    echo "========================================"
    log_success "Dify URL文件对象处理修复完成！"
    echo
    echo "修复内容："
    echo "1. ✅ 专门处理Dify URL文件对象"
    echo "2. ✅ 相对URL自动转换为完整URL"
    echo "3. ✅ 多Dify平台智能发现"
    echo "4. ✅ 请求头Origin识别"
    echo "5. ✅ 增强的错误处理和日志"
    echo "6. ✅ URL可访问性测试"
    echo
    echo "支持的Dify文件格式："
    echo "• URL文件对象：{\\"pic\\": {\\"url\\": \\"/files/...\\", \\"filename\\": \\"...\\"}}"
    echo "• 支持相对URL自动转换"
    echo "• 支持多个Dify平台"
    echo "• 智能URL发现和测试"
    echo
    echo "新增功能："
    echo "• /test_dify_url 接口：测试URL可访问性"
    echo "• /debug 接口：查看请求详情"
    echo "• 详细日志：记录所有处理步骤"
    echo "• 错误追踪：完整的错误信息"
    echo
    echo "Dify配置保持不变："
    echo "1. HTTP方法：POST"
    echo "2. URL：http://60.205.165.40:5000/extract"
    echo "3. Content-Type：application/json"
    echo "4. 请求体：直接传递Dify的文件对象"
    echo
    echo "现在应该能正确处理您提供的Dify文件对象了！"
    echo "========================================"
}

# 执行主函数
main "$@"
'''

# 保存脚本
with open('/tmp/fix_dify_url_only.sh', 'w', encoding='utf-8') as f:
    f.write(script_content)

print("✓ 已创建Dify URL文件对象处理修复脚本")
print(f"📁 脚本路径: /tmp/fix_dify_url_only.sh")
print("\n🚀 在服务器上执行以下命令：")
print("cat /tmp/fix_dify_url_only.sh > fix_dify_url_only.sh")
print("chmod +x fix_dify_url_only.sh")
print("./fix_dify_url_only.sh")

# 同时创建一个测试脚本
test_script = '''#!/bin/bash
# 测试Dify URL文件对象处理

echo "测试Dify URL文件对象处理..."

# 使用您提供的实际数据
test_data='{
    "pic": {
        "dify_model_identity": "__dify__file__",
        "id": null,
        "tenant_id": "113bd31e-1e5b-47df-95e2-c1013ae008f7",
        "type": "image",
        "transfer_method": "local_file",
        "remote_url": "/files/c159da49-67ce-4f96-9bdf-890ec6c12ed0/file-preview?timestamp=1764872047&nonce=853a2201b71749115a70114ad2899bdb&sign=uhe3zWMJvCtkxC2x6RimkY_yaSMQHGZd3n0Yw6k_k2E%3D",
        "related_id": "c159da49-67ce-4f96-9bdf-890ec6c12ed0",
        "filename": "微信图片_20251205020545_123_228.jpg",
        "extension": ".jpg",
        "mime_type": "image/jpeg",
        "size": 8729646,
        "url": "/files/c159da49-67ce-4f96-9bdf-890ec6c12ed0/file-preview?timestamp=1764872048&nonce=b54187d0cc3c747e06df4371fbac6af2&sign=Phd-HnEMFUm-6G6M0tWP7ECdyNorpBqQDRUnUtn2rbs%3D"
    }
}'

echo "发送调试请求..."
curl -s -X POST \\
    -H "Content-Type: application/json" \\
    -d "$test_data" \\
    http://60.205.165.40:5000/debug

echo
echo "如果调试接口显示了正确的请求信息，说明API能正确接收Dify的数据。"
echo "接下来可以尝试实际的提取接口："
echo "curl -s -X POST -H \\"Content-Type: application/json\\" -d '$test_data' http://60.205.165.40:5000/extract"
'''

with open('/tmp/test_dify_url.sh', 'w', encoding='utf-8') as f:
    f.write(test_script)

print("\n🔍 测试脚本也已创建：")
print("cat /tmp/test_dify_url.sh > test_dify_url.sh")
print("chmod +x test_dify_url.sh")
print("./test_dify_url.sh")

print("\n📋 问题分析总结：")
print("现在我们明白了！Dify传递的是：")
print("• 只有URL字段（相对路径）")
print("• 没有base64数据")
print("• 需要下载文件而不是直接获取数据")
print("• URL格式：/files/xxx/file-preview?...")
print("")
print("新的修复脚本将：")
print("• 正确处理只有URL的文件对象")
print("• 自动转换相对URL为完整URL")
print("• 智能发现可用的Dify平台URL")
print("• 下载并处理图片文件")
