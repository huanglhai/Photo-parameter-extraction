# Dify配置详细指南 - 本地模式

## 🎯 问题分析

您的Dify是本地安装的，云端API无法访问本地URL。需要配置Dify直接发送图片的Base64数据而不是URL。

## 📋 Dify HTTP请求节点配置步骤

### 步骤1：找到HTTP请求节点

1. 在Dify工作流中添加或编辑 **HTTP请求** 节点
2. 点击节点进入配置界面

### 步骤2：基础配置

| 配置项 | 设置值 | 说明 |
|--------|--------|------|
| **请求URL** | `http://60.205.165.40:5000/extract` | 云端API地址 |
| **请求方法** | `POST` | 使用POST方法 |
| **Content-Type** | `application/json` | 发送JSON格式数据 |

### 步骤3：请求体配置（关键步骤）

#### 🎯 方案A：直接JSON配置（推荐）

在请求体输入框中输入：

```json
{
  "pic": {
    "type": "image",
    "data": "{{#file#}}",
    "filename": "{{#filename#}}",
    "mime_type": "{{#mime_type#}}"
  }
}
```

#### 🎯 方案B：使用Dify文件变量

```json
{
  "pic": {
    "type": "image",
    "data": "{{file.base64}}",
    "filename": "{{file.name}}",
    "mime_type": "{{file.type}}"
  }
}
```

#### 🎯 方案C：手动变量映射

```json
{
  "pic": {
    "type": "image",
    "data": "{{input_file_base64}}",
    "filename": "{{input_file_name}}",
    "mime_type": "{{input_file_type}}"
  }
}
```

### 步骤4：查找文件发送配置

#### 🔍 在以下位置查找相关设置：

**位置1：节点设置 → 高级选项**
- ✅ 包含文件数据 / Include File Data
- ✅ 发送Base64编码 / Send Base64 Encoded
- ✅ 文件处理模式 / File Processing Mode

**位置2：请求配置 → 文件处理**
- ✅ 转换文件为Base64 / Convert Files to Base64
- ✅ 嵌入文件数据 / Embed File Data

**位置3：变量设置**
- ✅ 自动文件变量 / Auto File Variables
- ✅ 文件到Base64转换 / File to Base64 Conversion

### 步骤5：不同Dify版本的配置位置

#### 📱 Dify 0.6.x 版本
1. HTTP请求节点 → **请求配置** → **文件处理**
2. 勾选 **"发送文件数据"**
3. 选择 **"Base64编码"**

#### 📱 Dify 0.7.x 版本  
1. HTTP请求节点 → **高级设置** → **文件上传**
2. 启用 **"包含文件内容"**
3. 设置 **"编码格式"** 为 **Base64**

#### 📱 Dify 0.8.x+ 版本
1. HTTP请求节点 → **请求体** → **变量**
2. 点击文件变量 → **转换选项**
3. 选择 **"自动转换为Base64"**

## 🧪 测试和验证步骤

### 第1步：测试API连接
```bash
# 测试云端API是否可访问
curl http://60.205.165.40:5000/health
```

### 第2步：查看Dify发送的数据
在HTTP请求节点中：
1. 启用 **"调试模式"** 或 **"记录请求"**
2. 运行测试
3. 查看发送的请求数据

### 第3步：使用云端调试接口验证
```bash
# 在服务器上查看Dify发送的数据
curl -X POST -H "Content-Type: application/json" \
  -d '{"pic": {"type": "image", "data": "test", "filename": "test.jpg"}}' \
  http://60.205.165.40:5000/debug
```

## 🔧 如果找不到配置选项

### 方案1：使用代码节点预处理

在HTTP请求节点前添加 **代码节点**：

```javascript
// JavaScript代码
function main(input) {
    if (input.file && input.file.data) {
        return {
            pic: {
                type: "image",
                data: input.file.data, // 如果已经是base64
                filename: input.file.name || "image.jpg",
                mime_type: input.file.type || "image/jpeg"
            }
        };
    } else {
        throw new Error("未找到文件数据");
    }
}
```

### 方案2：使用模板节点

添加 **模板节点** 来格式化请求数据：

```json
{
  "pic": {
    "type": "image",
    "data": "{{file.data}}",
    "filename": "{{file.name}}",
    "mime_type": "{{file.type}}"
  }
}
```

### 方案3：检查Dify版本和插件

1. **查看Dify版本信息**
   - 设置 → 关于
   - 或访问 `http://localhost:3000/api/version`

2. **检查可用插件**
   - 设置 → 插件管理
   - 寻找文件处理相关插件

## 📸 配置截图示例

### 图1：HTTP请求节点基础配置
```
┌─────────────────────────────────────┐
│ HTTP请求                            │
├─────────────────────────────────────┤
│ 请求URL:                            │
│ http://60.205.165.40:5000/extract  │
│                                     │
│ 请求方法: POST                      │
│                                     │
│ Content-Type: application/json      │
│                                     │
│ [高级设置 ▼]                        │
└─────────────────────────────────────┘
```

### 图2：请求体配置
```
┌─────────────────────────────────────┐
│ 请求体                              │
├─────────────────────────────────────┤
│ {                                   │
│   "pic": {                          │
│     "type": "image",                │
│     "data": "{{file.base64}}",      │
│     "filename": "{{file.name}}",    │
│     "mime_type": "{{file.type}}"    │
│   }                                 │
│ }                                   │
└─────────────────────────────────────┘
```

### 图3：高级设置选项
```
┌─────────────────────────────────────┐
│ 高级设置                            │
├─────────────────────────────────────┤
│ ☑ 包含文件数据                      │
│ ☑ 转换为Base64编码                  │
│ ☐ 发送文件URL                       │
│ ☐ 使用多部分表单                    │
│                                     │
│ 超时时间: 30秒                      │
│ 重试次数: 3                         │
└─────────────────────────────────────┘
```

## 🚨 常见配置位置

### 在这些菜单中查找：

1. **节点右侧的设置图标** ⚙️
2. **节点下方的"高级选项"** 🔽
3. **工作流设置 → 变量配置** 📝
4. **请求配置 → 文件处理** 📁
5. **调试模式 → 请求数据** 🔍

### 关键词搜索：

在设置界面中搜索这些关键词：
- "文件" / "File"
- "Base64" / "编码"  
- "上传" / "Upload"
- "数据" / "Data"
- "包含" / "Include"

## 🆘 如果仍然找不到配置选项

### 最后的解决方案：

1. **升级Dify版本**
   ```bash
   # 备份数据
   # 下载最新版本
   # 重新安装
   ```

2. **使用Docker部署最新Dify**
   ```bash
   docker run -d --name dify \
     -p 3000:3000 \
     langgenius/dify-web:latest
   ```

3. **联系Dify支持**
   - GitHub Issues
   - 官方文档
   - 社区论坛

## 📞 需要帮助时

请提供以下信息：

1. **Dify版本号**
2. **HTTP请求节点的完整界面截图**
3. **可用的配置选项列表**
4. **当前的工作流配置**

这样我可以为您提供更精确的配置指导。

---

**💡 提示：** 如果您能提供Dify界面的截图，我可以帮您准确指出配置位置！
