# Dify 1.10.0 代码节点配置指南

## 🎯 工作流结构

```
[开始节点] → [代码节点] → [结束节点]
   ↓
上传本地图片
```

## 📋 第1步：开始节点配置

### 配置输入变量

1. **添加开始节点**
2. **配置输入变量**：

| 变量名 | 类型 | 说明 |
|--------|------|------|
| `image` | 文件 | 上传的本地图片 |
| `image_name` | 文本 | 图片名称（可选） |

### 设置方法：
1. 在开始节点中点击 **"+ 添加变量"**
2. 设置变量名为 `image`
3. 类型选择 **文件**
4. 接受类型选择 **图片**

## 📋 第2步：代码节点配置

### 基础配置

1. **添加代码节点**
2. **连接开始节点到代码节点**
3. **配置代码节点**：

#### **语言选择：** Python

#### **输入变量：**
- 确保代码节点能接收到 `image` 变量

#### **输出变量：**
- `result` - 处理结果

### 完整代码

```python
import base64
import requests
import json

def main(args):
    """
    处理上传的图片，调用云端API提取信息
    """
    
    # 1. 获取上传的图片文件
    try:
        image_file = args.get('image')
        if not image_file:
            return {
                'result': {
                    'success': False,
                    'error': 'NO_IMAGE',
                    'message': '未检测到图片文件'
                }
            }
        
        # 2. 读取图片文件内容
        if hasattr(image_file, 'read'):
            # 如果是文件对象
            image_data = image_file.read()
            filename = getattr(image_file, 'name', 'image.jpg')
            mime_type = getattr(image_file, 'mime_type', 'image/jpeg')
        elif isinstance(image_file, dict):
            # 如果是文件字典
            image_data = image_file.get('data', b'')
            filename = image_file.get('name', 'image.jpg')
            mime_type = image_file.get('mime_type', 'image/jpeg')
        else:
            # 其他情况
            return {
                'result': {
                    'success': False,
                    'error': 'INVALID_FILE_FORMAT',
                    'message': '不支持的文件格式'
                }
            }
        
        # 3. 转换为base64
        if isinstance(image_data, str):
            # 如果已经是字符串，假设是base64
            base64_data = image_data
        else:
            # 如果是二进制数据，转换为base64
            base64_data = base64.b64encode(image_data).decode('utf-8')
        
        # 4. 准备请求数据
        request_data = {
            "pic": {
                "type": "image",
                "data": base64_data,
                "filename": filename,
                "mime_type": mime_type
            }
        }
        
        # 5. 调用云端API
        api_url = "http://60.205.165.40:5000/extract"
        headers = {
            "Content-Type": "application/json"
        }
        
        response = requests.post(
            api_url,
            json=request_data,
            headers=headers,
            timeout=30
        )
        
        # 6. 处理响应
        if response.status_code == 200:
            try:
                api_result = response.json()
                return {
                    'result': {
                        'success': True,
                        'data': api_result,
                        'message': '图片信息提取成功'
                    }
                }
            except json.JSONDecodeError:
                return {
                    'result': {
                        'success': False,
                        'error': 'INVALID_RESPONSE',
                        'message': f'API响应格式错误: {response.text[:200]}'
                    }
                }
        else:
            return {
                'result': {
                    'success': False,
                    'error': 'API_ERROR',
                    'message': f'API调用失败: HTTP {response.status_code} - {response.text[:200]}'
                }
            }
            
    except requests.exceptions.Timeout:
        return {
            'result': {
                'success': False,
                'error': 'TIMEOUT',
                'message': 'API调用超时，请稍后重试'
            }
        }
    except requests.exceptions.ConnectionError:
        return {
            'result': {
                'success': False,
                'error': 'CONNECTION_ERROR',
                'message': '无法连接到API服务器，请检查网络连接'
            }
        }
    except Exception as e:
        return {
            'result': {
                'success': False,
                'error': 'PROCESSING_ERROR',
                'message': f'处理过程中发生错误: {str(e)}'
            }
        }

# 确保函数名正确
main = main
```

## 📋 第3步：结束节点配置

### 配置输出显示

1. **添加结束节点**
2. **连接代码节点到结束节点**
3. **配置输出变量**：
   - 添加变量 `result`，类型为 `对象`

### 显示设置

1. 在结束节点中配置结果显示
2. 可以设置为：
   - 显示完整JSON结果
   - 或者只显示关键信息

## 🔧 代码节点详细配置

### 输入变量配置

在代码节点中：

```
┌─────────────────────────────────────────┐
│ 代码节点                                │
├─────────────────────────────────────────┤
│ 语言: [Python ▼]                       │
│                                          │
│ 输入变量:                                │
│ ┌─────────────────────────────────────┐ │
│ │ 📁 image (文件类型)                 │ │
│ └─────────────────────────────────────┘ │
│                                          │
│ 输出变量:                                │
│ ┌─────────────────────────────────────┐ │
│ │ 📊 result (对象类型)                 │ │
│ └─────────────────────────────────────┘ │
│                                          │
│ [📝 编辑代码] [🧪 测试] [💾 保存]        │
└─────────────────────────────────────────┘
```

### 代码编辑器界面

将上面的代码复制到代码编辑器中：

```
┌─────────────────────────────────────────┐
│ Python代码编辑器                        │
├─────────────────────────────────────────┤
│ import base64                           │
│ import requests                         │
│ import json                             │
│                                         │
│ def main(args):                          │
│     """                                 │
│     处理上传的图片，调用云端API提取信息   │
│     """                                 │
│                                         │
│     # 1. 获取上传的图片文件              │
│     try:                                │
│         image_file = args.get('image')   │
│         if not image_file:               │
│             return {                     │
│                 'result': {              │
│                     'success': False,    │
│                     'error': 'NO_IMAGE', │
│                     'message': '未检测到图片文件' │
│                 }                        │
│             }                            │
│                                         │
│         # ... (完整代码如上)             │
│                                         │
│     except Exception as e:               │
│         return {                         │
│             'result': {                  │
│                 'success': False,         │
│                 'error': 'PROCESSING_ERROR', │
│                 'message': f'处理过程中发生错误: {str(e)}' │
│             }                             │
│         }                                 │
│                                         │
│ main = main                              │
│                                         │
│ [✅ 验证语法] [🧪 运行测试] [💾 保存]     │
└─────────────────────────────────────────┘
```

## 🧪 测试配置

### 测试步骤

1. **保存代码节点**
2. **点击"运行测试"**
3. **上传测试图片**
4. **查看结果**

### 预期测试结果

```json
{
  "success": true,
  "data": {
    "success": true,
    "data": {
      "filename": "test_image.jpg",
      "capture_time": "2023-12-01 14:30:25",
      "gps_info": {
        "latitude": 39.9042,
        "longitude": 116.4074,
        "location": "北京市朝阳区"
      },
      "camera_info": {
        "make": "Apple",
        "model": "iPhone 13 Pro"
      }
    }
  }
}
```

## 🔍 调试和故障排除

### 常见错误和解决方案

#### 错误1：未检测到图片文件
```
错误: NO_IMAGE
原因: 代码节点没有正确接收到图片文件
解决: 检查开始节点的变量配置，确保变量名为image且类型为文件
```

#### 错误2：连接错误
```
错误: CONNECTION_ERROR
原因: 无法连接到云端API
解决: 
1. 检查服务器地址是否正确
2. 检查网络连接
3. 测试API是否可访问: curl http://60.205.165.40:5000/health
```

#### 错误3：处理超时
```
错误: TIMEOUT
原因: API调用超时
解决: 
1. 增加timeout时间
2. 检查图片文件大小
3. 检查服务器性能
```

### 调试技巧

1. **添加调试输出**
```python
# 在代码中添加调试信息
print(f"接收到的图片: {type(image_file)}")
print(f"API URL: {api_url}")
print(f"请求数据大小: {len(json.dumps(request_data))}")
```

2. **分步测试**
```python
# 先测试文件读取
if isinstance(image_data, bytes):
    print(f"图片数据大小: {len(image_data)} bytes")
    print(f"Base64数据大小: {len(base64_data)} 字符")
```

## 🎯 优化建议

### 性能优化

1. **限制图片大小**
```python
# 添加大小限制
MAX_FILE_SIZE = 10 * 1024 * 1024  # 10MB
if len(image_data) > MAX_FILE_SIZE:
    return {
        'result': {
            'success': False,
            'error': 'FILE_TOO_LARGE',
            'message': '图片文件过大，请上传小于10MB的图片'
        }
    }
```

2. **缓存机制**
```python
# 可以添加简单的缓存
import hashlib

def get_file_hash(data):
    return hashlib.md5(data).hexdigest()

file_hash = get_file_hash(image_data)
# 可以在这里添加缓存逻辑
```

### 用户体验优化

1. **友好的错误信息**
2. **进度提示**
3. **结果格式化**

## 📋 完整配置检查清单

- [ ] 开始节点配置了image变量（文件类型）
- [ ] 代码节点语言设置为Python
- [ ] 代码节点输入变量包含image
- [ ] 代码节点输出变量包含result
- [ ] 代码已正确复制并保存
- [ ] 结束节点配置了result输出
- [ ] 所有节点正确连接
- [ ] 已进行测试运行

---

**💡 代码节点的优势：**
- 完全控制数据处理逻辑
- 灵活的错误处理
- 可以添加调试信息
- 不依赖HTTP请求节点的限制

按照这个指南配置，您的工作流应该能够正常处理本地图片并获取EXIF信息！
