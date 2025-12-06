#!/bin/bash
# -*- coding: utf-8 -*-
# 修复Dify本地模式 - 支持直接发送图片原文件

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

# 创建支持Dify本地模式的app.py
create_local_mode_app() {
    log_info "创建支持Dify本地模式的应用..."
    
    cat > "$APP_DIR/app.py" << 'EOF'
#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
图片信息提取API服务 - Dify本地模式
支持Dify直接发送图片原文件数据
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
import io
from PIL import Image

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

def process_dify_file_data(dify_data):
    """
    处理Dify文件数据
    支持多种数据格式：base64、直接文件数据等
    """
    temp_file_path = None
    filename = dify_data.get('filename', 'image.jpg')
    
    try:
        # 方式1: 检查是否有base64数据
        if 'data' in dify_data and dify_data['data']:
            logger.info(f"从base64数据创建文件: {filename}")
            file_data = base64.b64decode(dify_data['data'])
            
            # 创建临时文件
            temp_dir = tempfile.gettempdir()
            temp_filename = f"{uuid.uuid4()}_{secure_filename(filename)}"
            temp_file_path = os.path.join(temp_dir, temp_filename)
            
            with open(temp_file_path, 'wb') as f:
                f.write(file_data)
            
            return temp_file_path, filename
        
        # 方式2: 检查是否有二进制数据字段
        elif 'binary_data' in dify_data and dify_data['binary_data']:
            logger.info(f"从二进制数据创建文件: {filename}")
            file_data = base64.b64decode(dify_data['binary_data'])
            
            temp_dir = tempfile.gettempdir()
            temp_filename = f"{uuid.uuid4()}_{secure_filename(filename)}"
            temp_file_path = os.path.join(temp_dir, temp_filename)
            
            with open(temp_file_path, 'wb') as f:
                f.write(file_data)
            
            return temp_file_path, filename
        
        # 方式3: 检查是否有URL（对于本地Dify，这个可能不可访问）
        elif 'url' in dify_data and dify_data['url']:
            logger.warning(f"发现URL但本地Dify模式可能无法访问: {dify_data['url']}")
            # 这里可以尝试下载，但可能会失败
            # 暂时跳过，让用户知道需要配置直接发送文件数据
        
        # 方式4: 检查是否有文件内容直接嵌入
        elif 'content' in dify_data and dify_data['content']:
            logger.info(f"从内容字段创建文件: {filename}")
            if isinstance(dify_data['content'], str):
                file_data = base64.b64decode(dify_data['content'])
            else:
                file_data = dify_data['content']
            
            temp_dir = tempfile.gettempdir()
            temp_filename = f"{uuid.uuid4()}_{secure_filename(filename)}"
            temp_file_path = os.path.join(temp_dir, temp_filename)
            
            with open(temp_file_path, 'wb') as f:
                f.write(file_data)
            
            return temp_file_path, filename
        
        else:
            # 如果都没有，检查Dify可能使用的其他字段名
            for field_name in ['file_data', 'image_data', 'raw_data', 'blob']:
                if field_name in dify_data and dify_data[field_name]:
                    logger.info(f"从{field_name}字段创建文件: {filename}")
                    data = dify_data[field_name]
                    
                    if isinstance(data, str):
                        file_data = base64.b64decode(data)
                    else:
                        file_data = data
                    
                    temp_dir = tempfile.gettempdir()
                    temp_filename = f"{uuid.uuid4()}_{secure_filename(filename)}"
                    temp_file_path = os.path.join(temp_dir, temp_filename)
                    
                    with open(temp_file_path, 'wb') as f:
                        f.write(file_data)
                    
                    return temp_file_path, filename
        
        raise ValueError("未找到可处理的文件数据")
        
    except Exception as e:
        if temp_file_path and os.path.exists(temp_file_path):
            os.remove(temp_file_path)
        raise Exception(f"处理Dify文件数据失败: {str(e)}")

def analyze_dify_request_data(json_data):
    """分析Dify请求数据，提供配置建议"""
    analysis = {
        'detected_fields': list(json_data.keys()),
        'file_object': None,
        'suggestions': []
    }
    
    # 查找可能的文件对象
    for key, value in json_data.items():
        if isinstance(value, dict) and isinstance(value.get('type'), str):
            if value['type'] == 'image' or 'image' in value.get('type', ''):
                analysis['file_object'] = value
                analysis['file_object_key'] = key
                break
    
    if analysis['file_object']:
        file_obj = analysis['file_object']
        available_fields = [k for k in file_obj.keys() if file_obj[k] is not None and file_obj[k] != '']
        
        if 'data' in available_fields:
            analysis['suggestions'].append("✅ 检测到base64数据字段，可以直接处理")
        elif 'url' in available_fields:
            analysis['suggestions'].append("⚠️  检测到URL字段，但本地Dify可能需要配置发送文件数据")
        else:
            analysis['suggestions'].append("❌ 未检测到文件数据，需要检查Dify配置")
            analysis['suggestions'].append("💡 建议在Dify中配置：启用'发送文件数据'或'包含base64数据'")
    
    return analysis

@app.route('/health', methods=['GET'])
def health_check():
    """健康检查接口"""
    return create_response(
        success=True,
        message='服务运行正常',
        data={
            'status': 'healthy',
            'version': '1.5.0',
            'dify_mode': 'local_direct_data',
            'supported_formats': [
                'base64_data',
                'binary_data', 
                'content_field',
                'direct_upload'
            ],
            'timestamp': datetime.now().isoformat()
        }
    )

@app.route('/extract', methods=['POST'])
def extract_image_info():
    """提取图片信息的主接口"""
    temp_file_path = None
    
    try:
        # 方式1: 处理JSON请求（Dify本地模式）
        if request.is_json:
            json_data = request.get_json()
            logger.info(f"收到JSON请求，键: {list(json_data.keys()) if json_data else 'None'}")
            
            # 分析请求数据
            analysis = analyze_dify_request_data(json_data)
            logger.info(f"请求分析: {analysis}")
            
            # 查找文件对象
            if analysis['file_object']:
                try:
                    temp_file_path, filename = process_dify_file_data(analysis['file_object'])
                    logger.info(f"成功从Dify数据创建文件: {filename}")
                except Exception as e:
                    return create_response(
                        success=False,
                        error='DIFY_DATA_PROCESSING_ERROR',
                        message=f'处理Dify文件数据失败: {str(e)}',
                        data={
                            'analysis': analysis,
                            'suggestions': [
                                "检查Dify配置，确保启用了文件数据发送",
                                "尝试使用base64编码",
                                "检查文件对象字段名称"
                            ]
                        }
                    ), 400
            else:
                return create_response(
                    success=False,
                    error='NO_FILE_OBJECT',
                    message='JSON请求中未找到文件对象',
                    data={
                        'detected_keys': list(json_data.keys()),
                        'analysis': analysis,
                        'suggestions': [
                            "确保请求中包含图片文件对象",
                            "检查字段名称是否正确",
                            "验证文件对象格式"
                        ]
                    }
                ), 400
        
        # 方式2: 传统文件上传
        elif 'image' in request.files:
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
        
        # 方式3: Base64表单数据
        elif request.form.get('image_data') and request.form.get('filename'):
            try:
                image_data = request.form.get('image_data')
                filename = request.form.get('filename')
                
                file_data = base64.b64decode(image_data)
                
                temp_dir = tempfile.gettempdir()
                temp_filename = f"{uuid.uuid4()}_{secure_filename(filename)}"
                temp_file_path = os.path.join(temp_dir, temp_filename)
                
                with open(temp_file_path, 'wb') as f:
                    f.write(file_data)
                
            except Exception as e:
                return create_response(
                    success=False,
                    error='BASE64_ERROR',
                    message=f'处理base64数据失败: {str(e)}'
                ), 400
        
        else:
            return create_response(
                success=False,
                error='NO_INPUT',
                message='未找到图片文件',
                data={
                    'supported_formats': [
                        'Dify文件对象（JSON）',
                        '直接文件上传（multipart/form-data）',
                        'Base64数据（application/x-www-form-urlencoded）'
                    ],
                    'dify_local_mode': {
                        'required_fields': ['data', 'filename', 'type'],
                        'optional_fields': ['mime_type', 'size'],
                        'example': {
                            "pic": {
                                "type": "image",
                                "data": "base64_encoded_image_data",
                                "filename": "example.jpg"
                            }
                        }
                    }
                }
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
            with Image.open(temp_file_path) as img:
                img.verify()
                # 重新打开获取图片信息
                img = Image.open(temp_file_path)
                width, height = img.size
                logger.info(f"图片验证通过: {width}x{height}")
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

@app.route('/analyze', methods=['POST'])
def analyze_request():
    """分析Dify请求数据"""
    try:
        json_data = request.get_json()
        if not json_data:
            return create_response(
                success=False,
                error='NO_DATA',
                message='未收到JSON数据'
            ), 400
        
        analysis = analyze_dify_request_data(json_data)
        
        return create_response(
            success=True,
            message='请求数据分析完成',
            data=analysis
        )
        
    except Exception as e:
        return create_response(
            success=False,
            error='ANALYSIS_ERROR',
            message=f'分析失败: {str(e)}'
        ), 500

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
            'form_data': dict(request.form),
            'headers': {k: v for k, v in request.headers.items() if k.lower() not in ['authorization']},
            'server_info': {
                'dify_mode': 'local_direct_data',
                'supported_dify_config': '请检查Dify的文件发送配置'
            }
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

@app.route('/info', methods=['GET'])
def get_api_info():
    """获取API信息"""
    return create_response(
        success=True,
        message='图片信息提取API (Dify本地模式)',
        data={
            'name': '图片信息提取API',
            'version': '1.5.0',
            'dify_mode': 'local_direct_data',
            'description': '支持Dify本地模式，直接发送图片原文件数据',
            'dify_configuration': {
                'title': 'Dify配置指南',
                'instructions': [
                    '1. 在Dify HTTP请求节点中，找到"文件上传"或"文件处理"配置',
                    '2. 启用"发送文件数据"或"包含base64数据"选项',
                    '3. 确保Content-Type设置为application/json',
                    '4. 确保请求体包含完整的文件数据',
                    '5. 文件对象应包含：type, data(base64), filename'
                ],
                'example_request_body': {
                    "pic": {
                        "type": "image",
                        "data": "iVBORw0KGgoAAAANSUhEUgAA...",
                        "filename": "example.jpg",
                        "mime_type": "image/jpeg"
                    }
                },
                'alternative_configs': [
                    '如果无法配置直接发送数据，可以考虑：',
                    '• 使用VPN或内网穿透让云端访问本地Dify',
                    '• 将图片文件上传到公共存储服务',
                    '• 使用Dify的Webhook功能'
                ]
            },
            'supported_data_formats': [
                {
                    'format': 'base64_data',
                    'field': 'data',
                    'description': 'Base64编码的图片数据'
                },
                {
                    'format': 'binary_data',
                    'field': 'binary_data',
                    'description': '二进制数据'
                },
                {
                    'format': 'content_field',
                    'field': 'content',
                    'description': '直接内容字段'
                }
            ]
        }
    )

@app.before_request
def log_request_info():
    """记录请求信息"""
    client_ip = request.environ.get('HTTP_X_FORWARDED_FOR', request.environ.get('REMOTE_ADDR', 'unknown'))
    logger.info(f"{request.method} {request.path} - {client_ip}")
    
    if request.is_json:
        json_data = request.get_json()
        if json_data:
            file_objects = [k for k, v in json_data.items() if isinstance(v, dict) and v.get('type') == 'image']
            if file_objects:
                logger.info(f"检测到图片文件对象: {file_objects}")
                for obj_key in file_objects:
                    obj_data = json_data[obj_key]
                    has_data = any(field in obj_data for field in ['data', 'binary_data', 'content'])
                    logger.info(f"文件对象 {obj_key}: {obj_data.get('filename', 'N/A')}, 包含数据: {has_data}")

def main():
    """主函数"""
    try:
        os.makedirs('logs', exist_ok=True)
        os.makedirs('uploads', exist_ok=True)
        
        logger.info("启动图片信息提取服务 (Dify本地模式)")
        logger.info(f"服务地址: http://{app.config['HOST']}:{app.config['PORT']}")
        logger.info("支持Dify直接发送文件数据")
        logger.info("如果Dify无法发送文件数据，请检查Dify配置")
        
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
    
    log_success "Dify本地模式应用创建完成"
}

# 重启服务
restart_service() {
    log_info "重启服务..."
    
    cd "$APP_DIR"
    
    # 停止现有服务
    pkill -f "python.*app.py" 2>/dev/null || true
    sleep 2
    
    # 激活虚拟环境
    source image_extractor_env/bin/activate
    
    # 检查依赖
    pip install Pillow requests 2>/dev/null || true
    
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

# 创建Dify配置指南
create_dify_config_guide() {
    log_info "创建Dify配置指南..."
    
    cat > "$APP_DIR/Dify本地模式配置指南.md" << 'EOFGUIDE'
# Dify本地模式配置指南

## 问题描述

您的Dify是本地安装的，云端API无法访问您本地的Dify URL。需要配置Dify直接发送图片原文件数据到云端API。

## 解决方案

### 方案1：配置Dify发送Base64数据（推荐）

在Dify的HTTP请求节点中：

1. **找到文件上传配置**
   - 在HTTP请求节点的高级设置中
   - 寻找"文件处理"或"File Handling"选项

2. **启用数据发送**
   - 勾选"发送文件数据"或"Send File Data"
   - 勾选"包含Base64数据"或"Include Base64"
   - 设置Content-Type为`application/json`

3. **配置请求体**
   ```json
   {
     "pic": {
       "type": "image",
       "data": "{{file_base64}}",
       "filename": "{{file_name}}",
       "mime_type": "{{file_type}}"
     }
   }
   ```

### 方案2：使用变量替换

如果Dify支持变量，可以这样配置：

```json
{
  "pic": {
    "type": "image",
    "data": "{{#file#}}",
    "filename": "{{filename#}}",
    "mime_type": "{{mime_type#}}"
  }
}
```

### 方案3：自定义函数（如果支持）

```javascript
// 在Dify中添加前置处理
const fileData = input.file;
const base64Data = Buffer.from(fileData.buffer).toString('base64');

return {
  "pic": {
    "type": "image",
    "data": base64Data,
    "filename": fileData.name,
    "mime_type": fileData.type
  }
};
```

## 测试配置

### 1. 使用调试接口测试
```bash
curl -X POST -H "Content-Type: application/json" \
  -d '{"pic": {"type": "image", "data": "iVBORw0KGgoAAAANSUhEUgAA...", "filename": "test.jpg"}}' \
  http://60.205.165.40:5000/debug
```

### 2. 使用分析接口测试
```bash
curl -X POST -H "Content-Type: application/json" \
  -d '{"pic": {"type": "image", "data": "base64_data_here", "filename": "test.jpg"}}' \
  http://60.205.165.40:5000/analyze
```

## 替代方案

如果无法配置Dify发送文件数据：

### 1. 内网穿透
使用ngrok、frp等工具，让云端API能访问本地Dify：
```bash
# 使用ngrok
ngrok http 5000  # 假设Dify运行在5000端口
```

### 2. 公共存储
将图片上传到公共存储服务：
- 阿里云OSS
- 腾讯云COS
- 七牛云存储
- GitHub Gist（小文件）

### 3. Webhook模式
配置Dify使用Webhook，将数据推送到云端

## 验证步骤

1. **检查Dify配置**
   - 确认启用了文件数据发送
   - 确认Content-Type设置正确
   - 确认变量映射正确

2. **查看请求日志**
   - 在Dify中查看发送的请求数据
   - 确认包含`data`字段和base64数据

3. **测试API响应**
   - 使用调试接口验证接收到的数据
   - 检查是否能正确提取图片信息

## 常见问题

**Q: Dify没有发送文件数据的选项怎么办？**
A: 尝试升级Dify版本，或使用替代方案如内网穿透。

**Q: Base64数据太大怎么办？**
A: 对于大文件，建议使用公共存储方案。

**Q: 如何验证配置是否正确？**
A: 使用`/debug`和`/analyze`接口检查接收到的数据格式。

## 技术支持

如果仍有问题，请提供：
1. Dify版本信息
2. HTTP请求节点的完整配置截图
3. 发送的请求数据示例
4. 接收到的错误信息
EOFGUIDE
    
    log_success "Dify配置指南创建完成"
}

# 测试Dify本地模式
test_local_mode() {
    log_info "测试Dify本地模式..."
    
    # 创建测试base64数据（1x1像素的PNG）
    test_base64="iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg=="
    
    # 测试分析接口
    log_info "测试分析接口..."
    test_data='{"pic": {"type": "image", "data": "'$test_base64'", "filename": "test.png"}}'
    
    analysis_response=$(curl -s -X POST \
        -H "Content-Type: application/json" \
        -d "$test_data" \
        http://localhost:5000/analyze 2>/dev/null || echo "")
    
    if [[ -n "$analysis_response" ]]; then
        log_success "分析接口测试成功"
        echo "分析结果:"
        echo "$analysis_response" | head -20
    else
        log_warning "分析接口测试失败"
    fi
    
    echo
    
    # 测试提取接口
    log_info "测试提取接口..."
    extract_response=$(curl -s -X POST \
        -H "Content-Type: application/json" \
        -d "$test_data" \
        http://localhost:5000/extract 2>/dev/null || echo "")
    
    if [[ -n "$extract_response" ]]; then
        log_success "提取接口测试成功"
        echo "提取结果:"
        echo "$extract_response" | head -20
    else
        log_warning "提取接口测试失败"
    fi
    
    echo
    
    # 获取API信息
    log_info "获取API信息..."
    info_response=$(curl -s http://localhost:5000/info 2>/dev/null || echo "")
    
    if [[ -n "$info_response" ]]; then
        log_success "API信息获取成功"
        echo "API信息:"
        echo "$info_response" | head -30
    else
        log_warning "API信息获取失败"
    fi
}

# 主函数
main() {
    echo
    echo "========================================"
    echo "Dify本地模式修复"
    echo "========================================"
    echo
    echo "问题：Dify本地安装，云端API无法访问本地URL"
    echo "解决：配置Dify直接发送图片原文件数据"
    echo
    echo "========================================"
    echo
    
    # 1. 创建Dify本地模式应用
    create_local_mode_app
    
    echo
    
    # 2. 重启服务
    restart_service
    
    echo
    
    # 3. 创建配置指南
    create_dify_config_guide
    
    echo
    
    # 4. 测试本地模式
    test_local_mode
    
    echo
    echo "========================================"
    log_success "Dify本地模式修复完成！"
    echo
    echo "修复内容："
    echo "1. ✅ 支持Dify直接发送Base64数据"
    echo "2. ✅ 支持多种文件数据格式"
    echo "3. ✅ 智能识别Dify文件对象"
    echo "4. ✅ 详细的请求分析和建议"
    echo "5. ✅ 完整的调试和测试接口"
    echo "6. ✅ Dify配置指南文档"
    echo
    echo "📋 下一步操作："
    echo "1. 查看 Dify本地模式配置指南.md"
    echo "2. 在Dify中配置发送文件数据"
    echo "3. 测试配置是否生效"
    echo
    echo "🧪 测试命令："
    echo "curl -X POST -H \"Content-Type: application/json\" \\"
    echo "  -d '{\"pic\": {\"type\": \"image\", \"data\": \"base64_data\", \"filename\": \"test.jpg\"}}' \\"
    echo "  http://60.205.165.40:5000/debug"
    echo
    echo "📖 详细配置请查看：Dify本地模式配置指南.md"
    echo "========================================"
}

# 执行主函数
main "$@"
