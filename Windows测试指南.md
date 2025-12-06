# Windows系统测试指南

## 问题分析

您遇到的错误 `curl: (26) Failed to open/read local data from file/application` 是因为Windows的curl命令语法问题：

1. **文件路径使用了单引号** - Windows curl不需要单引号
2. **路径分隔符问题** - Windows使用反斜杠，但在curl中可能需要转义
3. **命令格式问题** - Windows命令行对特殊字符的处理不同

## 正确的Windows curl命令

### 方法一：使用PowerShell（推荐）

打开PowerShell（而不是cmd），然后执行：

```powershell
curl -X POST -F "image=@C:\Users\GIGABYTE\Desktop\test.jpg" http://60.205.165.40:5000/extract
```

### 方法二：使用cmd（传统命令提示符）

在cmd中执行：

```cmd
curl -X POST -F "image=@C:\Users\GIGABYTE\Desktop\test.jpg" http://60.205.165.40:5000/extract
```

### 方法三：如果路径包含空格，使用双引号

如果文件路径包含空格：

```powershell
curl -X POST -F "image=@C:\Users\GIGABYTE\Desktop\my test.jpg" http://60.205.165.40:5000/extract
```

### 方法四：使用相对路径

```powershell
# 先切换到图片所在目录
cd C:\Users\GIGABYTE\Desktop

# 然后使用相对路径
curl -X POST -F "image=@test.jpg" http://60.205.165.40:5000/extract
```

## Windows专用的测试脚本

### 创建PowerShell测试脚本

创建文件 `test-image.ps1`：

```powershell
# PowerShell图片测试脚本
param(
    [Parameter(Mandatory=$true)]
    [string]$ImagePath,
    
    [string]$ServerUrl = "http://60.205.165.40:5000"
)

# 检查文件是否存在
if (-not (Test-Path $ImagePath)) {
    Write-Host "错误: 图片文件不存在: $ImagePath" -ForegroundColor Red
    exit 1
}

try {
    Write-Host "正在测试图片: $ImagePath" -ForegroundColor Yellow
    Write-Host "服务器地址: $ServerUrl" -ForegroundColor Yellow
    Write-Host "正在上传和处理..." -ForegroundColor Yellow
    
    # 创建表单数据
    $form = @{
        image = Get-Item $ImagePath
    }
    
    # 发送请求
    $response = Invoke-RestMethod -Uri "$ServerUrl/extract" -Method Post -Form $form -TimeoutSec 30
    
    Write-Host "`n" + "="*50 -ForegroundColor Green
    Write-Host "测试结果:" -ForegroundColor Green
    Write-Host "="*50 -ForegroundColor Green
    
    # 转换为JSON并显示
    $json = $response | ConvertTo-Json -Depth 10
    Write-Host $json
    
    # 提取关键信息
    if ($response.success) {
        Write-Host "`n" + "="*50 -ForegroundColor Cyan
        Write-Host "关键信息摘要:" -ForegroundColor Cyan
        Write-Host "="*50 -ForegroundColor Cyan
        
        $data = $response.data
        
        # 文件信息
        Write-Host "文件名: $($data.filename)" -ForegroundColor White
        Write-Host "文件大小: $($data.file_size) bytes" -ForegroundColor White
        
        # 拍摄时间
        if ($data.capture_time) {
            Write-Host "拍摄时间: $($data.capture_time)" -ForegroundColor White
        } else {
            Write-Host "拍摄时间: 未找到" -ForegroundColor Yellow
        }
        
        # GPS信息
        if ($data.gps_info -and $data.gps_info.latitude) {
            Write-Host "GPS位置: $($data.gps_info.latitude), $($data.gps_info.longitude)" -ForegroundColor White
            if ($data.gps_info.location) {
                Write-Host "地址: $($data.gps_info.location)" -ForegroundColor White
            }
        } else {
            Write-Host "GPS位置: 未找到" -ForegroundColor Yellow
        }
        
        # 相机信息
        if ($data.camera_info) {
            Write-Host "相机: $($data.camera_info.make) $($data.camera_info.model)" -ForegroundColor White
            if ($data.camera_info.software) {
                Write-Host "软件: $($data.camera_info.software)" -ForegroundColor White
            }
        }
        
        # 图片尺寸
        if ($data.exif_data -and $data.exif_data.width) {
            Write-Host "图片尺寸: $($data.exif_data.width) x $($data.exif_data.height)" -ForegroundColor White
        }
    }
    
} catch {
    Write-Host "错误: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host "请检查:" -ForegroundColor Yellow
    Write-Host "1. 服务器地址是否正确" -ForegroundColor Yellow
    Write-Host "2. 服务器是否正在运行" -ForegroundColor Yellow
    Write-Host "3. 网络连接是否正常" -ForegroundColor Yellow
    Write-Host "4. 图片文件是否有效" -ForegroundColor Yellow
}
```

### 使用PowerShell脚本

```powershell
# 方法1: 直接传递参数
.\test-image.ps1 -ImagePath "C:\Users\GIGABYTE\Desktop\test.jpg"

# 方法2: 交互式使用
.\test-image.ps1
# 然后会提示输入图片路径

# 方法3: 指定不同的服务器
.\test-image.ps1 -ImagePath "C:\Users\GIGABYTE\Desktop\test.jpg" -ServerUrl "http://60.205.165.40:5000"
```

### 创建批处理文件测试脚本

创建文件 `test-image.bat`：

```batch
@echo off
chcp 65001 >nul
setlocal enabledelayedexpansion

echo 图片信息提取工具 - Windows测试脚本
echo ========================================

set "IMAGE_PATH=%~1"
if "%IMAGE_PATH%"=="" (
    set /p IMAGE_PATH="请输入图片文件路径: "
)

if not exist "%IMAGE_PATH%" (
    echo 错误: 图片文件不存在: %IMAGE_PATH%
    pause
    exit /b 1
)

echo 正在测试图片: %IMAGE_PATH%
echo 服务器地址: http://60.205.165.40:5000
echo 正在上传和处理...

curl -X POST -F "image=@%IMAGE_PATH%" http://60.205.165.40:5000/extract

if errorlevel 1 (
    echo.
    echo 错误: 请求失败
    echo 请检查:
    echo 1. 服务器地址是否正确
    echo 2. 服务器是否正在运行
    echo 3. 网络连接是否正常
    echo 4. 图片文件是否有效
)

echo.
pause
```

### 使用批处理文件

```batch
# 方法1: 拖拽图片文件到bat文件上

# 方法2: 命令行使用
test-image.bat "C:\Users\GIGABYTE\Desktop\test.jpg"

# 方法3: 双击运行，然后输入路径
test-image.bat
```

## 网页界面测试（推荐）

创建HTML文件 `test.html`，内容见之前的指南，然后：

1. 打开HTML文件
2. 选择您的图片文件
3. 点击"上传并提取信息"

## 故障排除

### 1. 文件路径问题

**错误示例：**
```cmd
curl -X POST -F "image='C:\Users\GIGABYTE\Desktop\test.jpg'" http://60.205.165.40:5000/extract
```

**正确示例：**
```cmd
curl -X POST -F "image=@C:\Users\GIGABYTE\Desktop\test.jpg" http://60.205.165.40:5000/extract
```

### 2. PowerShell执行策略

如果PowerShell提示无法执行脚本：

```powershell
# 临时允许脚本执行
Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser

# 或者绕过执行策略
PowerShell -ExecutionPolicy Bypass -File .\test-image.ps1
```

### 3. 检查网络连接

```powershell
# 测试服务器连通性
Test-NetConnection -ComputerName 60.205.165.40 -Port 5000

# 或者使用telnet
telnet 60.205.165.40 5000
```

### 4. 检查服务器状态

SSH连接到服务器检查：

```bash
ssh ubuntu@60.205.165.40
cd /home/ubuntu/image-extractor
./service.sh status
```

## 推荐的测试步骤

### 步骤1：验证服务器连通性

```powershell
# 测试健康检查接口
curl http://60.205.165.40:5000/health
```

### 步骤2：使用简单curl测试

```powershell
curl -X POST -F "image=@C:\Users\GIGABYTE\Desktop\test.jpg" http://60.205.165.40:5000/extract
```

### 步骤3：使用PowerShell脚本

```powershell
.\test-image.ps1 -ImagePath "C:\Users\GIGABYTE\Desktop\test.jpg"
```

### 步骤4：使用网页界面

打开HTML文件进行可视化测试

## 常见问题解答

### Q: 为什么我的curl命令失败？
A: 检查以下几点：
- 不要在文件路径周围使用单引号
- 确保使用 `@` 符号表示文件上传
- 检查文件路径是否正确

### Q: 如何处理包含空格的文件路径？
A: 使用双引号包围整个路径：
```powershell
curl -X POST -F "image=@C:\Users\GIGABYTE\Desktop\my test.jpg" http://60.205.165.40:5000/extract
```

### Q: 如何知道服务器是否正在运行？
A: 访问健康检查接口：
```powershell
curl http://60.205.165.40:5000/health
```

### Q: 如果返回连接错误怎么办？
A: 
1. 检查服务器IP地址是否正确
2. 确保防火墙允许5000端口
3. 确认服务器上的服务正在运行

## 总结

对于Windows用户，推荐的测试顺序是：

1. **最简单**：使用PowerShell执行单个curl命令
2. **更方便**：使用PowerShell脚本 `test-image.ps1`
3. **最友好**：使用HTML网页界面
4. **批量测试**：使用批处理文件 `test-image.bat`

选择最适合您的方式开始测试！
