# Dify 1.10.0 工作流导入指南

## 🎯 已生成的文件

我已经为您生成了一个完整的Dify 1.10.0工作流文件：`图片信息提取工作流.yaml`

## 📥 如何导入工作流

### **方法1：通过Dify界面导入（推荐）**

1. **登录您的Dify 1.10.0**
2. **进入"工作空间"**
3. **点击"创建应用"**
4. **选择"从YAML导入"**
5. **上传文件** `图片信息提取工作流.yaml`
6. **点击"导入"**

### **方法2：通过API导入**

如果您有Dify的API访问权限：

```bash
curl -X POST \
  "http://您的Dify地址/api/v1/apps/import" \
  -H "Authorization: Bearer 您的API密钥" \
  -H "Content-Type: application/yaml" \
  --data-binary @图片信息提取工作流.yaml
```

## 🔧 工作流功能说明

### **工作流结构**
```
[开始节点] → [代码节点] → [结束节点]
   ↓
上传图片文件
```

### **节点说明**

#### **1. 开始节点**
- **输入变量**：`image`（文件类型）
- **功能**：接收用户上传的图片文件

#### **2. 代码节点**
- **功能**：处理图片并调用API
- **智能处理**：自动适配不同的文件变量结构
- **API调用**：`http://60.205.165.40:5000/extract`

#### **3. 结束节点**
- **输出**：提取的图片信息
- **格式**：结构化JSON数据

### **智能适配特性**

代码节点会自动处理以下情况：

1. **直接文件对象**
   ```python
   if hasattr(image_var, 'read'):
       # 直接读取文件内容
   ```

2. **字典结构**
   ```python
   # 自动查找数据属性
   for key in ['data', 'content', 'blob', 'file_data', 'binary']:
       if key in image_var:
           base64_data = image_var[key]
   ```

3. **URL结构**
   ```python
   # 自动下载图片
   if 'url' in image_var:
       response = requests.get(image_var['url'])
   ```

4. **字符串格式**
   ```python
   # 直接使用字符串数据
   base64_data = str(image_var)
   ```

## 🧪 测试工作流

### **测试步骤**

1. **导入工作流后**
2. **点击"测试"**
3. **上传一张包含EXIF信息的图片**
4. **查看输出结果**

### **预期输出**

成功时返回：
```json
{
  "success": true,
  "data": {
    "success": true,
    "data": {
      "filename": "photo.jpg",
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
  },
  "message": "图片信息提取成功"
}
```

## 🔍 故障排除

### **常见问题**

#### **1. 导入失败**
- 检查文件是否完整
- 确认Dify版本兼容性（1.10.0+）
- 检查YAML格式是否正确

#### **2. API调用失败**
- 确认服务器地址正确：`http://60.205.165.40:5000`
- 检查网络连接
- 验证API服务是否运行

#### **3. 图片处理失败**
- 确认图片包含EXIF信息
- 检查图片格式（支持JPG、PNG、TIFF等）
- 查看详细错误信息

### **调试方法**

#### **查看执行日志**
1. 在Dify中进入工作流编辑
2. 点击"运行日志"
3. 查看详细的执行信息

#### **修改API地址**
如果需要修改API地址，编辑代码节点中的这行：
```python
api_url = "http://60.205.165.40:5000/extract"
```

## 🎨 自定义配置

### **修改显示信息**

#### **修改应用名称和描述**
在JSON文件中修改：
```json
{
  "app": {
    "name": "您的自定义名称",
    "description": "您的自定义描述"
  }
}
```

#### **修改欢迎语**
在JSON文件中修改：
```json
{
  "features": {
    "opening_statement": "您的自定义欢迎语"
  }
}
```

#### **修改建议问题**
在JSON文件中修改：
```json
{
  "features": {
    "suggested_questions": [
      "自定义问题1",
      "自定义问题2",
      "自定义问题3"
    ]
  }
}
```

## 📱 使用场景

### **适用场景**
- 📸 **照片分析**：提取拍摄时间和地点
- 🗺️ **旅行记录**：整理旅行照片的地理位置
- 📱 **设备信息**：获取拍摄设备信息
- 🔍 **版权验证**：验证照片的原始信息

### **示例对话**
```
用户：上传一张照片
AI：我来为您分析这张照片...

结果：
- 拍摄时间：2023年12月1日 14:30:25
- 拍摄地点：北京市朝阳区
- 拍摄设备：iPhone 13 Pro
- 文件大小：2.5MB
```

## 🔧 高级配置

### **添加预处理**

如果需要在调用API前进行图片预处理，可以在代码节点中添加：

```python
# 图片预处理示例
from PIL import Image
import io

def preprocess_image(image_data):
    # 调整图片大小
    img = Image.open(io.BytesIO(image_data))
    img = img.resize((1024, 1024))
    
    # 转换为RGB
    if img.mode != 'RGB':
        img = img.convert('RGB')
    
    # 保存为字节流
    buffer = io.BytesIO()
    img.save(buffer, format='JPEG', quality=85)
    return buffer.getvalue()
```

### **添加缓存机制**

```python
# 简单的缓存机制
import hashlib
import time

cache = {}

def get_cache_key(image_data):
    return hashlib.md5(image_data).hexdigest()

def get_cached_result(key):
    if key in cache:
        result, timestamp = cache[key]
        if time.time() - timestamp < 3600:  # 1小时缓存
            return result
    return None

def set_cache(key, result):
    cache[key] = (result, time.time())
```

## 📋 导入检查清单

- [ ] 确认Dify版本为1.10.0或更高
- [ ] 下载`图片信息提取工作流.yaml`文件
- [ ] 确认API服务器运行正常
- [ ] 测试网络连接到API服务器
- [ ] 准备测试图片（包含EXIF信息）
- [ ] 导入工作流并测试功能

---

**🎉 恭喜！您现在可以直接导入这个完整的工作流，无需手动配置任何节点！**

工作流已经包含了所有必要的代码和配置，智能适配各种文件变量格式，应该能够在您的Dify 1.10.0中正常工作。
