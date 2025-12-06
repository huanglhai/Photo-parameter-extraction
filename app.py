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
from flask import Flask, request, jsonify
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
            response['data'] = data
        if message:
            response['message'] = message
    else:
        if error:
            response['error'] = error
        if message:
            response['message'] = message
    
    return jsonify(response)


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
            
            # 确保数据可以被JSON序列化
            serializable_info = make_json_serializable(image_info)
            
            # 记录访问日志
            client_ip = request.environ.get('HTTP_X_FORWARDED_FOR', request.environ.get('REMOTE_ADDR', 'unknown'))
            logger.info(f"成功处理图片 {file.filename}，客户端IP: {client_ip}")
            
            # 返回结果
            return create_response(
                success=True,
                data=serializable_info,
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
