# Dify HTTP请求节点配置指南

## 📋 配置概述

本指南详细介绍如何在Dify平台中配置HTTP请求节点来调用您的图片信息提取API。

## 🎯 配置目标

- **API地址**：`http://60.205.165.40:5000/extract`
- **请求方法**：POST
- **内容类型**：`multipart/form-data`
- **主要功能**：提取图片的拍摄时间和GPS位置信息

## 🚀 详细配置步骤

### 第一步：创建HTTP请求节点

1. **在Dify工作流中添加节点**
   - 点击"+"按钮添加新节点
   - 选择"HTTP请求"节点
   - 将节点拖拽到工作流中

2. **重命名节点**
   - 双击节点标题
   - 修改为"图片信息提取"或"提取图片EXIF信息"

### 第二步：配置基本参数

#### 1. **请求URL配置**
```
URL: http://60.205.165.40:5000/extract
```

#### 2. **请求方法选择**
```
方法: POST
```

#### 3. **请求头配置**
点击"Headers"部分，添加以下请求头：

| Key | Value | 说明 |
|-----|-------|------|
| Content-Type | multipart/form-data | 文件上传必需 |
|Accept  | application/json | 接受JSON响应 |
| User-Agent | Dify-Workflow/1.0 | 可选，标识来源 |

### 第三步：配置请求体（Body）

#### **选择Body类型**
```
Body类型: multipart/form-data
```

#### **添加表单参数**

**参数1：图片文件**
```
Key: image
类型: file
必填: 是
描述: 要分析的图片文件
```

**参数2（可选）：变量绑定**
如果图片来自上游节点：

```
Key: image
类型: file
必填: 是
来源: {{上传图片节点.file}}  # 从上游文件上传节点获取
```

### 第四步：配置响应处理

#### **超时设置**
```
超时时间: 30秒
重试次数: 2次
```

#### **响应格式**
```
期望响应类型: JSON
```

## 🔧 变量绑定示例

### 场景1：用户上传图片

如果您的流程中有"文件上传"节点：

1. **文件上传节点**
   - 节点名称：用户上传图片
   - 输出变量：`uploaded_file`

2. **HTTP请求节点配置**
   ```
   Key: image
   类型: file
   值: {{用户上传图片.uploaded_file}}
   ```

### 场景2：从URL获取图片

如果需要先下载图片再分析：

1. **添加HTTP请求节点1（下载图片）**
   ```
   URL: {{image_url}}
   方法: GET
   响应处理: 保存为文件变量 downloaded_image
   ```

2. **添加HTTP请求节点2（分析图片）**
   ```
   URL: http://60.205.165.40:5000/extract
   方法: POST
   Body: multipart/form-data
   Key: image
   值: {{下载图片.downloaded_image}}
   ```

## 📊 响应数据解析

### 预期响应格式

```json
{
  "success": true,
  "timestamp": "2025-12-05T01:27:42.789499",
  "data": {
    "filename": "example.jpg",
    "file_size": 10849341,
    "capture_time": "2025-11-29 10:18:32",
    "gps_info": {
      "status": "no_gps_data",
      "message": "图片不包含GPS信息"
    },
    "camera_info": {
      "lens_model": "OPPO Find X6 back camera 5.59mm f/1.8",
      "iso": 80,
      "f_number": 1.8,
      "exposure_time": 0.009993253,
      "focal_length": 5.59
    },
    "dimensions": {
      "width": 4096,
      "height": 3072,
      "format": "JPEG",
      "mode": "RGB"
    }
  },
  "message": "图片信息提取成功"
}
```

### 提取关键字段

在后续节点中，您可以使用以下变量路径：

**拍摄时间**
```
{{图片信息提取.response.data.capture_time}}
```

**GPS状态**
```
{{图片信息提取.response.data.gps_info.status}}
{{图片信息提取.response.data.gps_info.message}}
```

**相机信息**
```
{{图片信息提取.response.data.camera_info.lens_model}}
{{图片信息提取.response.data.camera_info.iso}}
{{图片信息提取.response.data.camera_info.f_number}}
```

**图片尺寸**
```
{{图片信息提取.response.data.dimensions.width}}
{{图片信息提取.response.data.dimensions.height}}
```

## 🎨 完整工作流示例

### 示例1：简单图片分析流程

```
开始 → 用户上传图片 → 图片信息提取 → 结果处理 → 结束
```

**配置详情：**

1. **用户上传图片节点**
   - 类型：文件上传
   - 允许格式：jpg, jpeg, png
   - 输出变量：`user_image`

2. **图片信息提取节点（HTTP请求）**
   - URL：`http://60.205.165.40:5000/extract`
   - 方法：POST
   - Body：multipart/form-data
   - Key：`image`，值：`{{用户上传图片.user_image}}`
   - 输出变量：`exif_result`

3. **结果处理节点（LLM）**
   - 系统提示：分析用户上传的图片信息，提取并展示拍摄时间和相机参数
   - 用户输入：`根据以下图片信息生成友好的回复：{{图片信息提取.exif_result}}`

### 示例2：GPS信息专门处理

```
开始 → 上传图片 → 提取EXIF → 判断GPS → 位置分析 → 结果展示 → 结束
```

**条件判断配置：**

```javascript
// 在条件节点中判断是否有GPS信息
{{图片信息提取.response.data.gps_info.status}} === "location_found"
```

## 🔍 调试和测试

### 1. **测试单个节点**

点击HTTP请求节点的"测试"按钮：

**测试文件选择：**
- 选择一张包含EXIF信息的图片
- 或者输入测试图片的URL

**预期结果：**
- 状态码：200
- 响应时间：< 5秒
- 返回格式：JSON

### 2. **常见错误排查**

**错误1：连接超时**
```
解决方案：
1. 检查服务器IP地址是否正确
2. 确认防火墙设置允许5000端口
3. 增加超时时间到60秒
```

**错误2：415 Unsupported Media Type**
```
解决方案：
1. 确认Content-Type设置为multipart/form-data
2. 检查文件格式是否支持
```

**错误3：400 Bad Request**
```
解决方案：
1. 确认参数名是"image"（不是"file"或其他）
2. 检查文件是否为空
```

## 📝 高级配置

### 1. **错误处理**

在HTTP请求节点后添加"错误处理"分支：

```javascript
// 检查响应状态
{{图片信息提取.status_code}} !== 200
```

**错误处理逻辑：**
```text
抱歉，图片处理失败。请检查：
1. 图片格式是否支持（需要JPG/PNG格式）
2. 图片是否损坏
3. 网络连接是否正常
```

### 2. **性能优化**

**并发处理：**
- 设置最大并发数：5
- 连接池大小：10

**缓存配置：**
- 相同图片的EXIF信息缓存：1小时
- 使用文件哈希作为缓存键

### 3. **安全配置**

**API密钥保护（可选）：**

如果需要添加API密钥：

1. **修改服务器端**
   ```python
   # 在app.py中添加密钥验证
   API_KEY = "your_secret_key"
   
   @app.before_request
   def check_api_key():
       if request.headers.get('X-API-Key') != API_KEY:
           return jsonify({"error": "Invalid API key"}), 401
   ```

2. **Dify配置请求头**
   ```
   Key: X-API-Key
   Value: your_secret_key
   ```

## 🎯 最佳实践

### 1. **变量命名规范**

```
✅ 推荐命名：
- image_file
- exif_data
- capture_time
- gps_location

❌ 避免命名：
- img
- data
- time
- loc
```

### 2. **错误消息处理**

```javascript
// 在条件节点中处理不同情况
if ({{图片信息提取.response.success}}) {
    // 成功处理逻辑
} else {
    // 错误处理逻辑
    return "图片信息提取失败：" + {{图片信息提取.response.message}}
}
```

### 3. **结果格式化**

使用LLM节点格式化输出：

```
系统提示：
你是一个专业的照片分析师。请根据用户上传的图片EXIF信息，生成一个友好、详细的报告。

要求：
1. 提取拍摄时间（如果没有，说明可能原因）
2. 分析GPS位置（如果有，显示具体位置；如果没有，解释可能原因）
3. 介绍相机参数和拍摄条件
4. 给出摄影建议

用户输入：
{{图片信息提取.response}}
```

## 📋 配置检查清单

在完成配置后，请确认以下项目：

- [ ] URL地址正确：`http://60.205.165.40:5000/extract`
- [ ] 请求方法：POST
- [ ] Content-Type：multipart/form-data
- [ ] 参数名：image
- [ ] 参数类型：file
- [ ] 变量绑定正确
- [ ] 超时时间设置合理
- [ ] 错误处理配置完整
- [ ] 响应数据解析正确

## 🚀 部署和监控

### 1. **部署前检查**

1. **API连通性测试**
   ```bash
   curl -X POST -F "image=@test.jpg" http://60.205.165.40:5000/extract
   ```

2. **响应时间监控**
   - 正常响应时间：< 3秒
   - 最大可接受：< 10秒

### 2. **运行时监控**

监控以下指标：
- API调用成功率
- 平均响应时间
- 错误日志频率
- 并发用户数

---

## 📞 技术支持

如果在配置过程中遇到问题：

1. **检查服务器状态**
   ```bash
   ssh ubuntu@60.205.165.40
   cd /home/ubuntu/image-extractor
   ./service.sh status
   ```

2. **查看API日志**
   ```bash
   tail -f logs/app.log
   ```

3. **测试API接口**
   ```bash
   curl -X GET http://60.205.165.40:5000/health
   ```

**现在您可以在Dify中配置HTTP请求节点来调用您的图片信息提取API了！**
