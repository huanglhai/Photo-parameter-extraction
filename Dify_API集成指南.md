# 图片信息提取API - Dify集成指南

## 📋 API接口概览

这是一个基于Flask的图片信息提取服务，可以从图片中提取EXIF数据，包括拍摄时间、GPS位置、相机信息等。

### 🌐 服务基础信息
- **服务地址**: `http://localhost:5000` (可配置)
- **API版本**: 1.0.0
- **支持格式**: JPG, JPEG, PNG, TIFF, BMP, GIF, WebP, RAW, CR2, NEF, ARW, DNG
- **最大文件大小**: 50MB (可配置)
- **请求格式**: multipart/form-data

---

## 🔗 API接口详情

### 1. 健康检查接口

**接口地址**: `GET /health`

**功能**: 检查服务运行状态

**响应示例**:
```json
{
  "success": true,
  "timestamp": "2023-12-01T14:30:25.123456",
  "message": "服务运行正常",
  "data": {
    "status": "healthy",
    "version": "1.0.0",
    "timestamp": "2023-12-01T14:30:25.123456"
  }
}
```

---

### 2. API信息接口

**接口地址**: `GET /info`

**功能**: 获取API详细信息和支持的格式

**响应示例**:
```json
{
  "success": true,
  "timestamp": "2023-12-01T14:30:25.123456",
  "message": "图片信息提取API",
  "data": {
    "name": "图片信息提取API",
    "version": "1.0.0",
    "description": "提取图片的EXIF信息，包括拍摄时间和GPS位置",
    "endpoints": {
      "health": {
        "method": "GET",
        "path": "/health",
        "description": "健康检查"
      },
      "extract": {
        "method": "POST",
        "path": "/extract",
        "description": "提取图片信息",
        "parameters": {
          "image": {
            "type": "file",
            "required": true,
            "description": "要分析的图片文件"
          }
        }
      },
      "info": {
        "method": "GET",
        "path": "/info",
        "description": "API信息"
      }
    },
    "supported_formats": ["jpg", "jpeg", "png", "tiff", "tif", "bmp", "gif", "webp", "raw", "cr2", "nef", "arw", "dng"],
    "max_file_size": "50MB"
  }
}
```

---

### 3. 图片信息提取接口 🎯

**接口地址**: `POST /extract`

**功能**: 提取图片的完整EXIF信息

**请求参数**:
- **image** (文件): 要分析的图片文件，必需参数

**请求格式**: `multipart/form-data`

**成功响应示例**:
```json
{
  "success": true,
  "timestamp": "2023-12-01T14:30:25.123456",
  "message": "图片信息提取成功",
  "data": {
    "filename": "example.jpg",
    "file_size": 2048576,
    "capture_time": "2023-12-01 14:30:25",
    "gps_info": {
      "latitude": 39.9042,
      "latitude_ref": "N",
      "longitude": 116.4074,
      "longitude_ref": "E",
      "altitude": 50.0,
      "altitude_ref": 0,
      "gps_time": "2023-12-01 14:30:25",
      "location": "北京"
    },
    "camera_info": {
      "make": "Canon",
      "model": "EOS 5D Mark IV",
      "software": "Digital Photo Professional 4.0",
      "iso": 400,
      "f_number": 2.8,
      "exposure_time": 0.005,
      "focal_length": 85.0
    },
    "dimensions": {
      "width": 6720,
      "height": 4480,
      "format": "JPEG",
      "mode": "RGB"
    },
    "exif_data": {
      "ExifVersion": "0230",
      "DateTimeOriginal": "2023:12:01 14:30:25",
      "Make": "Canon",
      "Model": "EOS 5D Mark IV",
      "Software": "Digital Photo Professional 4.0"
    }
  }
}
```

**错误响应示例**:
```json
{
  "success": false,
  "timestamp": "2023-12-01T14:30:25.123456",
  "error": "MISSING_FILE",
  "message": "未找到图片文件，请确保上传了image参数"
}
```

---

## 🚀 Dify集成配置

### 方式一：HTTP请求节点配置

#### 1. 基础配置
在Dify工作流中添加"HTTP请求"节点，配置如下：

**请求设置**:
- **方法**: `POST`
- **URL**: `http://your-server-ip:5000/extract`
- **Headers**: 
  ```
  Content-Type: multipart/form-data
  ```

#### 2. 文件上传配置
**Body设置**:
- **类型**: `form-data`
- **参数名**: `image`
- **值**: 选择文件变量（如：`sys.files` 或具体的文件变量）

#### 3. 变量映射
在Dify中，上传的文件通常存储在以下变量中：
- `sys.files`: 所有上传的文件列表
- `file.url`: 文件的临时URL
- `file.name`: 文件名

#### 4. 响应处理
HTTP请求节点的输出可以直接使用，响应结构如下：
```json
{{response.body}}
```

### 方式二：代码节点集成

如果需要更复杂的处理逻辑，可以使用代码节点：

```python
import requests
import json

def main(file_input):
    # 获取文件信息
    if isinstance(file_input, dict) and 'url' in file_input:
        file_url = file_input['url']
        file_name = file_input.get('name', 'image.jpg')
    else:
        return {"error": "Invalid file input"}
    
    try:
        # 下载文件
        response = requests.get(file_url)
        if response.status_code != 200:
            return {"error": "Failed to download file"}
        
        # 上传到图片提取服务
        files = {'image': (file_name, response.content, 'image/jpeg')}
        extract_response = requests.post(
            'http://your-server-ip:5000/extract',
            files=files,
            timeout=30
        )
        
        if extract_response.status_code == 200:
            return extract_response.json()
        else:
            return {
                "error": "API request failed",
                "status_code": extract_response.status_code,
                "message": extract_response.text
            }
            
    except Exception as e:
        return {"error": str(e)}
```

---

## 📝 响应数据结构说明

### 主要字段说明

| 字段 | 类型 | 说明 |
|------|------|------|
| `success` | boolean | 请求是否成功 |
| `message` | string | 响应消息 |
| `data` | object | 提取的图片信息 |
| `timestamp` | string | 响应时间戳 |

### data字段详细说明

#### 基础信息
- `filename`: 文件名
- `file_size`: 文件大小（字节）
- `capture_time`: 拍摄时间

#### GPS信息 (gps_info)
- `latitude`: 纬度（十进制）
- `longitude`: 经度（十进制）
- `altitude`: 海拔高度
- `location`: 位置描述（如：北京）
- `gps_time`: GPS时间戳

#### 相机信息 (camera_info)
- `make`: 相机制造商
- `model`: 相机型号
- `software`: 处理软件
- `iso`: ISO感光度
- `f_number`: 光圈值
- `exposure_time`: 曝光时间
- `focal_length`: 焦距

#### 图片尺寸 (dimensions)
- `width`: 宽度（像素）
- `height`: 高度（像素）
- `format`: 图片格式
- `mode`: 颜色模式

#### 完整EXIF数据 (exif_data)
包含所有可提取的EXIF标签信息

---

## ⚠️ 错误代码说明

| 错误代码 | HTTP状态码 | 说明 |
|----------|------------|------|
| `MISSING_FILE` | 400 | 未上传文件 |
| `EMPTY_FILENAME` | 400 | 文件名为空 |
| `INVALID_FILE` | 400 | 文件格式不支持 |
| `FILE_TOO_LARGE` | 413 | 文件大小超过限制 |
| `FILE_NOT_FOUND` | 500 | 处理时文件丢失 |
| `PROCESSING_ERROR` | 500 | 处理图片时出错 |
| `SERVER_ERROR` | 500 | 服务器内部错误 |
| `NOT_FOUND` | 404 | 接口不存在 |
| `METHOD_NOT_ALLOWED` | 405 | 请求方法不允许 |

---

## 🔧 部署和配置

### 1. 环境要求
- Python 3.7+
- 依赖包见 `requirements.txt`

### 2. 启动服务
```bash
# 安装依赖
pip install -r requirements.txt

# 启动服务
python app.py
```

### 3. 环境变量配置
```bash
# 服务器配置
export HOST=0.0.0.0
export PORT=5000
export DEBUG=False

# 文件配置
export MAX_CONTENT_LENGTH=52428800  # 50MB
export UPLOAD_FOLDER=uploads

# 安全配置
export SECRET_KEY=your-secret-key
export RATE_LIMIT_ENABLED=True
export MAX_REQUESTS_PER_MINUTE=60
```

### 4. Docker部署（推荐）
```dockerfile
FROM python:3.9-slim

WORKDIR /app
COPY requirements.txt .
RUN pip install -r requirements.txt

COPY . .
EXPOSE 5000

CMD ["python", "app.py"]
```

---

## 🧪 测试验证

### 使用内置测试脚本
```bash
# 测试所有接口
python test_api.py

# 测试指定服务器
python test_api.py http://your-server-ip:5000
```

### 使用curl测试
```bash
# 健康检查
curl http://localhost:5000/health

# API信息
curl http://localhost:5000/info

# 图片提取
curl -X POST -F "image=@test.jpg" http://localhost:5000/extract
```

---

## 📊 性能优化建议

1. **文件大小限制**: 根据需求调整 `MAX_CONTENT_LENGTH`
2. **并发处理**: 使用 Gunicorn 部署多进程服务
3. **缓存机制**: 启用缓存减少重复处理
4. **CDN加速**: 对大文件使用CDN上传
5. **异步处理**: 对于大批量处理考虑异步队列

---

## 🔒 安全注意事项

1. **文件验证**: 服务已包含文件格式验证
2. **大小限制**: 防止大文件攻击
3. **速率限制**: 可配置API调用频率限制
4. **临时文件**: 自动清理临时上传文件
5. **访问控制**: 生产环境建议添加认证

---

## 📞 故障排除

### 常见问题

1. **连接超时**: 检查服务器状态和网络连接
2. **文件格式错误**: 确认上传的是支持的图片格式
3. **内存不足**: 减少并发量或增加服务器内存
4. **权限问题**: 检查文件目录权限设置

### 日志查看
```bash
# 查看应用日志
tail -f logs/app.log

# 查看错误日志
tail -f logs/error.log
```

---

## 📚 更多资源

- [项目README](./项目文件说明.md)
- [部署指南](./图片信息提取工具部署指南.md)
- [Dify配置指南](./Dify配置详细指南.md)
- [故障排除](./服务启动故障排除指南.md)

---

**最后更新**: 2023-12-01
**版本**: v1.0.0
