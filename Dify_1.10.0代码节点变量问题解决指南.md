# Dify 1.10.0 代码节点变量问题解决指南

## 🎯 问题分析

**您遇到的问题：** 代码节点输入变量不能选择简单变量，只能选择带属性变量

**原因：** 这是Dify 1.10.0代码节点的正常行为 - 对于文件类型变量，Dify会自动将其包装为对象，提供多个属性。

## 📋 理解Dify 1.10.0的文件变量结构

### 文件变量的属性结构

当您在开始节点定义一个文件类型变量 `image` 时，Dify会自动创建以下结构：

```json
{
  "image": {
    "data": "base64编码的文件数据",
    "name": "文件名.jpg",
    "mime_type": "image/jpeg",
    "size": 1024000,
    "extension": "jpg",
    "url": "文件URL（如果有）"
  }
}
```

### 可用的属性

| 属性名 | 类型 | 说明 |
|--------|------|------|
| `image.data` | 字符串 | Base64编码的文件内容 |
| `image.name` | 字符串 | 原始文件名 |
| `image.mime_type` | 字符串 | MIME类型 |
| `image.size` | 数字 | 文件大小（字节） |
| `image.extension` | 字符串 | 文件扩展名 |
| `image.url` | 字符串 | 文件URL（如果可用） |

## 🔧 解决方案

### 方案1：使用属性变量（推荐）

在代码节点中，选择具体的属性：

#### **输入变量配置：**
- 选择 `image.data` 而不是 `image`
- 选择 `image.name` 如果需要文件名
- 选择 `image.mime_type` 如果需要MIME类型

#### **修改后的代码：**

```python
import base64
import requests
import json

def main(args):
    """
    使用Dify 1.10.0的属性变量处理图片
    """
    
    try:
        # 1. 从属性变量获取数据
        base64_data = args.get('image_data')  # image.data
        filename = args.get('image_name') or 'image.jpg'  # image.name
        mime_type = args.get('image_mime_type') or 'image/jpeg'  # image.mime_type
        
        if not base64_data:
            return {
                'result': {
                    'success': False,
                    'error': 'NO_IMAGE_DATA',
                    'message': '未检测到图片数据'
                }
            }
        
        # 2. 准备请求数据
        request_data = {
            "pic": {
                "type": "image",
                "data": base64_data,  # 已经是base64格式
                "filename": filename,
                "mime_type": mime_type
            }
        }
        
        # 3. 调用云端API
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
        
        # 4. 处理响应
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

main = main
```

### 方案2：在代码中处理完整对象

如果您想访问完整的文件对象：

```python
import base64
import requests
import json

def main(args):
    """
    处理完整的文件对象
    """
    
    try:
        # 1. 获取完整的文件对象
        image_obj = args.get('image')  # 完整的image对象
        
        if not image_obj:
            return {
                'result': {
                    'success': False,
                    'error': 'NO_IMAGE',
                    'message': '未检测到图片文件'
                }
            }
        
        # 2. 从对象中提取数据
        base64_data = image_obj.get('data')
        filename = image_obj.get('name', 'image.jpg')
        mime_type = image_obj.get('mime_type', 'image/jpeg')
        
        # 3. 后续处理...
        request_data = {
            "pic": {
                "type": "image",
                "data": base64_data,
                "filename": filename,
                "mime_type": mime_type
            }
        }
        
        # 4. 调用API（同方案1）
        # ...
        
    except Exception as e:
        return {
            'result': {
                'success': False,
                'error': 'PROCESSING_ERROR',
                'message': f'处理过程中发生错误: {str(e)}'
            }
        }

main = main
```

## 📋 详细配置步骤

### 第1步：开始节点配置

1. **添加开始节点**
2. **添加文件变量**：
   - 变量名：`image`
   - 类型：**文件**
   - 接受类型：**图片**

### 第2步：代码节点输入变量配置

#### **方法A：使用属性变量（推荐）**

在代码节点的输入变量中添加：

| 输入变量名 | 对应的开始变量属性 | 说明 |
|------------|-------------------|------|
| `image_data` | `image.data` | 图片的base64数据 |
| `image_name` | `image.name` | 图片文件名 |
| `image_mime_type` | `image.mime_type` | MIME类型 |

#### **方法B：使用完整对象**

在代码节点的输入变量中添加：

| 输入变量名 | 对应的开始变量 | 说明 |
|------------|-----------------|------|
| `image` | `image` | 完整的文件对象 |

### 第3步：选择正确的配置方法

#### **推荐：方法A（属性变量）**

**优势：**
- 数据直接可用，无需额外处理
- 更清晰的数据流
- 减少代码复杂度

**配置步骤：**
1. 在代码节点输入变量中，点击"添加变量"
2. 选择 `image.data` 并重命名为 `image_data`
3. 选择 `image.name` 并重命名为 `image_name`
4. 选择 `image.mime_type` 并重命名为 `image_mime_type`

#### **备选：方法B（完整对象）**

**优势：**
- 可以访问所有文件属性
- 更灵活的处理方式

**配置步骤：**
1. 在代码节点输入变量中，添加 `image` 变量
2. 在代码中使用 `args.get('image').get('data')` 等方式访问

## 🔍 在Dify界面中的具体操作

### 选择属性变量的步骤：

```
┌─────────────────────────────────────────┐
│ 代码节点 → 输入变量                      │
├─────────────────────────────────────────┤
│ [+ 添加变量]                             │
│                                         │
│ 点击后显示：                             │
│ ┌─────────────────────────────────────┐ │
│ │ 📁 image (文件对象)                  │ │
│ │ ├─ 📄 image.data                     │ │
│ │ ├─ 🏷️  image.name                    │ │
│ │ ├─ 🏷️  image.mime_type               │ │
│ │ ├─ 📊 image.size                      │ │
│ │ └─ 🔗 image.url                      │ │
│ │                                     │ │
│ │ 选择: 📄 image.data                  │ │
│ │ 输入变量名: [image_data]             │ │
│ │ [确认]                               │ │
│ └─────────────────────────────────────┘ │
└─────────────────────────────────────────┘
```

### 变量映射关系：

| 开始节点变量 | 代码节点输入变量 | 代码中使用 |
|-------------|-----------------|------------|
| `image.data` | `image_data` | `args.get('image_data')` |
| `image.name` | `image_name` | `args.get('image_name')` |
| `image.mime_type` | `image_mime_type` | `args.get('image_mime_type')` |

## 🧪 测试和验证

### 测试步骤：

1. **配置完成后保存**
2. **点击"运行测试"**
3. **上传一张图片**
4. **检查代码节点是否正确接收到数据**

### 调试代码（添加到代码开头）：

```python
def main(args):
    # 调试信息
    print("接收到的所有参数:")
    for key, value in args.items():
        print(f"  {key}: {type(value)} = {value}")
    
    # 继续原有逻辑...
```

## 💡 最佳实践建议

### 1. 使用属性变量（推荐）
- 更直接的数据访问
- 减少代码复杂度
- 更好的可读性

### 2. 错误处理
```python
# 检查必要的数据
base64_data = args.get('image_data')
if not base64_data:
    return {
        'result': {
            'success': False,
            'error': 'NO_IMAGE_DATA',
            'message': '未接收到图片数据，请检查输入变量配置'
        }
    }
```

### 3. 数据验证
```python
# 验证base64数据
import base64
try:
    # 尝试解码验证
    base64.b64decode(base64_data)
except Exception as e:
    return {
        'result': {
            'success': False,
            'error': 'INVALID_BASE64',
            'message': f'无效的base64数据: {str(e)}'
        }
    }
```

---

**总结：** Dify 1.10.0代码节点对文件变量的处理是正常的，使用属性变量是推荐的做法。这样设计提供了更好的数据访问控制和灵活性。
