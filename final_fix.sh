#!/bin/bash
# -*- coding: utf-8 -*-
# 最终修复脚本 - 彻底解决JSON序列化问题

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

# 修复app.py文件
fix_app_py() {
    log_info "修复app.py文件..."
    
    cat > "$APP_DIR/app.py" << 'EOF'
#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
图片信息提取API服务
提供RESTful API接口用于提取图片的EXIF信息
"""

import os
import sys
import logging
import json
from datetime import datetime
from flask import Flask, request, jsonify, Response
from werkzeug.utils import secure_filename
from werkzeug.exceptions import RequestEntityTooLarge
import tempfile
import uuid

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
    return '.' in filename and \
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


@app.route('/health', methods=['GET'])
def health_check():
    """健康检查接口"""
    return create_response(
        success=True,
        message='服务运行正常',
        data={
            'status': 'healthy',
            'version': '1.0.0',
            'timestamp': datetime.now().isoformat()
        }
    )


@app.route('/extract', methods=['POST'])
def extract_image_info():
    """
    提取图片信息的主要接口
    
    请求格式：multipart/form-data
    参数：image (图片文件)
    """
    try:
        # 检查是否有文件上传
        if 'image' not in request.files:
            return create_response(
                success=False,
                error='MISSING_FILE',
                message='未找到图片文件，请确保上传了image参数'
            ), 400
        
        file = request.files['image']
        
        # 检查文件名是否为空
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
        temp_path = os.path.join(temp_dir, temp_filename)
        
        try:
            # 保存上传的文件到临时位置
            file.save(temp_path)
            logger.info(f"文件已保存到临时路径: {temp_path}")
            
            # 提取图片信息
            logger.info(f"开始提取图片信息: {file.filename}")
            image_info = extractor.extract_all_info(temp_path)
            
            # 记录访问日志
            client_ip = request.environ.get('HTTP_X_FORWARDED_FOR', request.environ.get('REMOTE_ADDR', 'unknown'))
            logger.info(f"成功处理图片 {file.filename}，客户端IP: {client_ip}")
            
            # 返回结果（create_response内部会处理序列化）
            return create_response(
                success=True,
                data=image_info,
                message='图片信息提取成功'
            )
            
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
            try:
                if os.path.exists(temp_path):
                    os.remove(temp_path)
                    logger.info(f"临时文件已清理: {temp_path}")
            except Exception as e:
                logger.warning(f"清理临时文件失败: {str(e)}")
    
    except RequestEntityTooLarge:
        return create_response(
            success=False,
            error='FILE_TOO_LARGE',
            message=f'文件大小超过限制，最大允许: {app.config["MAX_CONTENT_LENGTH"] // (1024*1024)}MB'
        ), 413
    
    except Exception as e:
        logger.error(f"服务器内部错误: {str(e)}", exc_info=True)
        return create_response(
            success=False,
            error='SERVER_ERROR',
            message='服务器内部错误'
        ), 500


@app.route('/info', methods=['GET'])
def get_api_info():
    """获取API信息"""
    return create_response(
        success=True,
        message='图片信息提取API',
        data={
            'name': '图片信息提取API',
            'version': '1.0.0',
            'description': '提取图片的EXIF信息，包括拍摄时间和GPS位置',
            'endpoints': {
                'health': {
                    'method': 'GET',
                    'path': '/health',
                    'description': '健康检查'
                },
                'extract': {
                    'method': 'POST',
                    'path': '/extract',
                    'description': '提取图片信息',
                    'parameters': {
                        'image': {
                            'type': 'file',
                            'required': True,
                            'description': '要分析的图片文件'
                        }
                    }
                },
                'info': {
                    'method': 'GET',
                    'path': '/info',
                    'description': 'API信息'
                }
            },
            'supported_formats': list(app.config['ALLOWED_EXTENSIONS']),
            'max_file_size': f"{app.config['MAX_CONTENT_LENGTH'] // (1024*1024)}MB"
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
    logger.info(f"收到请求: {request.method} {request.path} 来自: {client_ip}")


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
EOF
    
    if [ $? -eq 0 ]; then
        log_success "app.py文件修复完成"
    else
        log_error "app.py文件修复失败"
        return 1
    fi
}

# 验证修复
verify_fix() {
    log_info "验证修复..."
    
    cd "$APP_DIR"
    source "$VENV_DIR/bin/activate"
    
    python -c "
try:
    from extract_info import make_json_serializable, ImageExtractor
    print('✓ 成功导入 make_json_serializable')
    print('✓ 成功导入 ImageExtractor')
    
    # 测试序列化函数
    extractor = ImageExtractor()
    test_obj = {'test': 'value', 'number': 123, 'nested': {'inner': 'data'}}
    result = make_json_serializable(test_obj)
    print(f'✓ JSON序列化函数工作正常: {result}')
    
    # 测试app.py导入
    import app
    print('✓ app.py导入成功')
    
    print('✓ 所有验证通过')
except ImportError as e:
    print(f'✗ 导入失败: {e}')
    exit(1)
except Exception as e:
    print(f'✗ 验证失败: {e}')
    exit(1)
"
    
    if [ $? -eq 0 ]; then
        log_success "修复验证完成"
    else
        log_error "修复验证失败"
        return 1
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
    source "$VENV_DIR/bin/activate"
    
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
        echo "响应: $response"
    else
        log_warning "服务健康检查失败，查看日志..."
        if [[ -f "logs/app.log" ]]; then
            echo "最近日志:"
            tail -10 logs/app.log
        fi
    fi
}

# 创建测试图片
create_test_image() {
    log_info "创建测试图片..."
    
    cd "$APP_DIR"
    source "$VENV_DIR/bin/activate"
    
    python -c "
from PIL import Image
import os

# 创建一个测试图片
img = Image.new('RGB', (800, 600), color='blue')
img.save('final_test_image.jpg', 'JPEG', quality=95)

print('✓ 测试图片已创建: final_test_image.jpg')
print(f'文件大小: {os.path.getsize(\"final_test_image.jpg\")} bytes')
"
    
    if [ -f "final_test_image.jpg" ]; then
        log_success "测试图片创建成功"
        
        # 测试上传这个图片
        log_info "测试上传创建的图片..."
        response=$(curl -s -X POST -F "image=@final_test_image.jpg" http://localhost:5000/extract 2>/dev/null || echo "")
        
        if [[ -n "$response" ]]; then
            echo "测试响应: $response"
            if echo "$response" | grep -q '"success":true'; then
                log_success "测试图片处理成功！JSON序列化问题已解决！"
            else
                log_warning "测试图片处理仍然失败"
            fi
        else
            log_warning "无法测试上传功能"
        fi
    else
        log_error "测试图片创建失败"
    fi
}

# 主函数
main() {
    echo
    echo "========================================"
    echo "最终修复脚本 - 彻底解决JSON序列化问题"
    echo "========================================"
    echo
    
    # 进入项目目录
    cd "$APP_DIR"
    
    # 1. 修复app.py文件
    fix_app_py
    
    echo
    
    # 2. 验证修复
    verify_fix
    
    echo
    
    # 3. 重启服务
    restart_service
    
    echo
    
    # 4. 创建测试图片并测试
    create_test_image
    
    echo
    echo "========================================"
    log_success "最终修复完成！"
    echo
    echo "关键修改："
    echo "1. 在create_response函数中直接处理JSON序列化"
    echo "2. 使用make_json_serializable确保所有数据都可序列化"
    echo "3. 使用Response对象而不是jsonify避免Flask内部序列化问题"
    echo
    echo "现在可以重新测试您的图片上传:"
    echo "curl -X POST -F \"image=@/path/to/image.jpg\" http://60.205.165.40:5000/extract"
    echo "========================================"
}

# 执行主函数
main "$@"
