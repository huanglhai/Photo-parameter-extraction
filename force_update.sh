#!/bin/bash
# -*- coding: utf-8 -*-
# 强制更新脚本 - 确保文件是最新的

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

# 强制更新extract_info.py文件
update_extract_info() {
    log_info "强制更新extract_info.py文件..."
    
    cat > "$APP_DIR/extract_info.py" << 'EOF'
#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
图片信息提取核心模块
用于提取图片的EXIF信息，包括拍摄时间、GPS位置等
"""

import os
import logging
from datetime import datetime
from PIL import Image
from PIL.ExifTags import TAGS, GPSTAGS
import json

def make_json_serializable(obj):
    """
    将对象转换为JSON可序列化的格式
    
    Args:
        obj: 需要序列化的对象
        
    Returns:
        JSON可序列化的对象
    """
    if obj is None:
        return None
    elif isinstance(obj, (str, int, float, bool)):
        return obj
    elif isinstance(obj, dict):
        return {key: make_json_serializable(value) for key, value in obj.items()}
    elif isinstance(obj, (list, tuple)):
        return [make_json_serializable(item) for item in obj]
    elif hasattr(obj, '__iter__') and not isinstance(obj, str):
        return [make_json_serializable(item) for item in obj]
    else:
        # 处理PIL的特殊数据类型
        try:
            # 尝试转换为字符串
            return str(obj)
        except:
            # 如果无法转换，返回类型信息
            return f"Unserializable({type(obj).__name__})"

class ImageExtractor:
    """图片信息提取器"""
    
    def __init__(self):
        """初始化提取器"""
        self.logger = logging.getLogger(__name__)
        
        # 支持的图片格式
        self.supported_formats = {
            '.jpg', '.jpeg', '.png', '.tiff', '.tif', 
            '.bmp', '.gif', '.webp', '.raw', '.cr2', 
            '.nef', '.arw', '.dng'
        }
    
    def is_supported_format(self, file_path):
        """检查文件格式是否支持"""
        _, ext = os.path.splitext(file_path.lower())
        return ext in self.supported_formats
    
    def extract_exif_data(self, image_path):
        """
        提取图片的EXIF数据
        
        Args:
            image_path (str): 图片文件路径
            
        Returns:
            dict: 包含所有EXIF数据的字典
        """
        try:
            # 打开图片
            image = Image.open(image_path)
            
            # 获取EXIF数据
            exif_data = image._getexif()
            
            if not exif_data:
                self.logger.warning(f"图片 {image_path} 不包含EXIF数据")
                return {}
            
            # 解析EXIF标签
            exif_dict = {}
            for tag_id, value in exif_data.items():
                tag = TAGS.get(tag_id, tag_id)
                
                # 特殊处理GPS信息
                if tag == "GPSInfo":
                    gps_data = self._parse_gps_info(value)
                    exif_dict[tag] = gps_data
                else:
                    # 尝试转换bytes为字符串
                    if isinstance(value, bytes):
                        try:
                            value = value.decode('utf-8')
                        except UnicodeDecodeError:
                            try:
                                value = value.decode('latin-1')
                            except UnicodeDecodeError:
                                value = str(value)
                    
                    exif_dict[tag] = value
            
            return exif_dict
            
        except Exception as e:
            self.logger.error(f"提取EXIF数据失败: {str(e)}")
            return {}
    
    def _parse_gps_info(self, gps_info):
        """
        解析GPS信息
        
        Args:
            gps_info: GPS原始数据
            
        Returns:
            dict: 解析后的GPS信息
        """
        gps_data = {}
        
        try:
            for tag_id, value in gps_info.items():
                tag = GPSTAGS.get(tag_id, tag_id)
                gps_data[tag] = value
            
            # 转换GPS坐标为十进制格式
            if 'GPSLatitude' in gps_data and 'GPSLatitudeRef' in gps_data:
                gps_data['latitude_decimal'] = self._convert_to_decimal(
                    gps_data['GPSLatitude'], 
                    gps_data['GPSLatitudeRef']
                )
            
            if 'GPSLongitude' in gps_data and 'GPSLongitudeRef' in gps_data:
                gps_data['longitude_decimal'] = self._convert_to_decimal(
                    gps_data['GPSLongitude'], 
                    gps_data['GPSLongitudeRef']
                )
            
            return gps_data
            
        except Exception as e:
            self.logger.error(f"解析GPS信息失败: {str(e)}")
            return {}
    
    def _convert_to_decimal(self, gps_coord, ref):
        """
        将GPS坐标转换为十进制格式
        
        Args:
            gps_coord: GPS坐标 (度, 分, 秒)
            ref: 参考方向 (N/S, E/W)
            
        Returns:
            float: 十进制坐标
        """
        try:
            degrees = float(gps_coord[0])
            minutes = float(gps_coord[1])
            seconds = float(gps_coord[2])
            
            decimal = degrees + (minutes / 60.0) + (seconds / 3600.0)
            
            if ref in ['S', 'W']:
                decimal = -decimal
            
            return decimal
            
        except (TypeError, ValueError, IndexError) as e:
            self.logger.error(f"坐标转换失败: {str(e)}")
            return None
    
    def get_capture_time(self, exif_data):
        """
        获取拍摄时间
        
        Args:
            exif_data (dict): EXIF数据字典
            
        Returns:
            str: 格式化的拍摄时间，如果无法获取则返回None
        """
        time_fields = [
            'DateTimeOriginal',  # 原始拍摄时间
            'DateTime',          # 修改时间
            'DateTimeDigitized'  # 数字化时间
        ]
        
        for field in time_fields:
            if field in exif_data:
                try:
                    time_str = exif_data[field]
                    # 解析时间格式
                    if isinstance(time_str, str):
                        # 尝试不同的时间格式
                        time_formats = [
                            '%Y:%m:%d %H:%M:%S',
                            '%Y-%m-%d %H:%M:%S',
                            '%Y/%m/%d %H:%M:%S'
                        ]
                        
                        for fmt in time_formats:
                            try:
                                dt = datetime.strptime(time_str, fmt)
                                return dt.strftime('%Y-%m-%d %H:%M:%S')
                            except ValueError:
                                continue
                
                except Exception as e:
                    self.logger.warning(f"解析拍摄时间失败: {str(e)}")
                    continue
        
        return None
    
    def get_gps_info(self, exif_data):
        """
        获取GPS信息
        
        Args:
            exif_data (dict): EXIF数据字典
            
        Returns:
            dict: GPS信息字典
        """
        gps_info = {}
        
        if 'GPSInfo' not in exif_data:
            return gps_info
        
        gps_data = exif_data['GPSInfo']
        
        try:
            # 获取经纬度
            if 'latitude_decimal' in gps_data:
                gps_info['latitude'] = gps_data['latitude_decimal']
                gps_info['latitude_ref'] = gps_data.get('GPSLatitudeRef', 'N')
            
            if 'longitude_decimal' in gps_data:
                gps_info['longitude'] = gps_data['longitude_decimal']
                gps_info['longitude_ref'] = gps_data.get('GPSLongitudeRef', 'E')
            
            # 获取海拔高度
            if 'GPSAltitude' in gps_data:
                try:
                    altitude = float(gps_data['GPSAltitude'])
                    gps_info['altitude'] = altitude
                    gps_info['altitude_ref'] = gps_data.get('GPSAltitudeRef', 0)
                except (ValueError, TypeError):
                    pass
            
            # 获取GPS时间戳
            if 'GPSTimeStamp' in gps_data and 'GPSDateStamp' in gps_data:
                try:
                    time_stamp = gps_data['GPSTimeStamp']
                    date_stamp = gps_data['GPSDateStamp']
                    
                    if isinstance(time_stamp, (list, tuple)) and len(time_stamp) >= 3:
                        hour = int(time_stamp[0])
                        minute = int(time_stamp[1])
                        second = int(time_stamp[2])
                        
                        gps_time = f"{date_stamp} {hour:02d}:{minute:02d}:{second:02d}"
                        gps_info['gps_time'] = gps_time
                        
                except Exception as e:
                    self.logger.warning(f"解析GPS时间失败: {str(e)}")
            
            # 尝试获取地理位置描述（这里可以集成地理编码服务）
            if 'latitude' in gps_info and 'longitude' in gps_info:
                location = self._get_location_description(
                    gps_info['latitude'], 
                    gps_info['longitude']
                )
                if location:
                    gps_info['location'] = location
            
        except Exception as e:
            self.logger.error(f"处理GPS信息失败: {str(e)}")
        
        return gps_info
    
    def _get_location_description(self, latitude, longitude):
        """
        根据经纬度获取地理位置描述
        注意：这是一个简化的实现，实际项目中可以使用地理编码API
        
        Args:
            latitude (float): 纬度
            longitude (float): 经度
            
        Returns:
            str: 位置描述
        """
        try:
            # 这里可以使用地理编码服务，如Google Maps API、百度地图API等
            # 为了简化，这里返回一个基本的位置信息
            
            # 中国主要城市的大致坐标范围
            locations = {
                '北京': (39.9, 116.4),
                '上海': (31.2, 121.5),
                '广州': (23.1, 113.3),
                '深圳': (22.5, 114.1),
                '杭州': (30.3, 120.2),
                '成都': (30.7, 104.1),
                '武汉': (30.6, 114.3),
                '西安': (34.3, 108.9),
            }
            
            # 找到最近的城市
            min_distance = float('inf')
            nearest_city = None
            
            for city, (lat, lon) in locations.items():
                distance = ((latitude - lat) ** 2 + (longitude - lon) ** 2) ** 0.5
                if distance < min_distance:
                    min_distance = distance
                    nearest_city = city
            
            if min_distance < 2.0:  # 如果距离在2度范围内
                return nearest_city
            
            return f"位置未知 ({latitude:.4f}, {longitude:.4f})"
            
        except Exception as e:
            self.logger.error(f"获取位置描述失败: {str(e)}")
            return None
    
    def get_camera_info(self, exif_data):
        """
        获取相机信息
        
        Args:
            exif_data (dict): EXIF数据字典
            
        Returns:
            dict: 相机信息字典
        """
        camera_info = {}
        
        # 相机制造商
        if 'Make' in exif_data:
            camera_info['make'] = str(exif_data['Make'])
        
        # 相机型号
        if 'Model' in exif_data:
            camera_info['model'] = str(exif_data['Model'])
        
        # 软件/固件
        if 'Software' in exif_data:
            camera_info['software'] = str(exif_data['Software'])
        
        # ISO感光度
        if 'ISOSpeedRatings' in exif_data:
            camera_info['iso'] = exif_data['ISOSpeedRatings']
        
        # 光圈值
        if 'FNumber' in exif_data:
            try:
                f_number = exif_data['FNumber']
                if isinstance(f_number, (list, tuple)):
                    f_number = f_number[0] / f_number[1] if len(f_number) == 2 else f_number[0]
                camera_info['f_number'] = float(f_number)
            except (ValueError, TypeError, IndexError):
                pass
        
        # 曝光时间
        if 'ExposureTime' in exif_data:
            try:
                exposure_time = exif_data['ExposureTime']
                if isinstance(exposure_time, (list, tuple)):
                    exposure_time = exposure_time[0] / exposure_time[1] if len(exposure_time) == 2 else exposure_time[0]
                camera_info['exposure_time'] = float(exposure_time)
            except (ValueError, TypeError, IndexError):
                pass
        
        # 焦距
        if 'FocalLength' in exif_data:
            try:
                focal_length = exif_data['FocalLength']
                if isinstance(focal_length, (list, tuple)):
                    focal_length = focal_length[0] / focal_length[1] if len(focal_length) == 2 else focal_length[0]
                camera_info['focal_length'] = float(focal_length)
            except (ValueError, TypeError, IndexError):
                pass
        
        return camera_info
    
    def get_image_dimensions(self, image_path):
        """
        获取图片尺寸信息
        
        Args:
            image_path (str): 图片文件路径
            
        Returns:
            dict: 包含宽度、高度的字典
        """
        try:
            with Image.open(image_path) as image:
                return {
                    'width': image.width,
                    'height': image.height,
                    'format': image.format,
                    'mode': image.mode
                }
        except Exception as e:
            self.logger.error(f"获取图片尺寸失败: {str(e)}")
            return {}
    
    def extract_all_info(self, image_path):
        """
        提取图片的所有信息
        
        Args:
            image_path (str): 图片文件路径
            
        Returns:
            dict: 包含所有信息的字典
        """
        if not os.path.exists(image_path):
            raise FileNotFoundError(f"图片文件不存在: {image_path}")
        
        if not self.is_supported_format(image_path):
            raise ValueError(f"不支持的文件格式: {image_path}")
        
        # 获取文件基本信息
        file_stat = os.stat(image_path)
        
        result = {
            'filename': os.path.basename(image_path),
            'file_size': file_stat.st_size,
            'capture_time': None,
            'gps_info': {},
            'camera_info': {},
            'exif_data': {},
            'dimensions': {}
        }
        
        try:
            # 提取EXIF数据
            exif_data = self.extract_exif_data(image_path)
            result['exif_data'] = exif_data
            
            # 提取拍摄时间
            result['capture_time'] = self.get_capture_time(exif_data)
            
            # 提取GPS信息
            result['gps_info'] = self.get_gps_info(exif_data)
            
            # 提取相机信息
            result['camera_info'] = self.get_camera_info(exif_data)
            
            # 获取图片尺寸
            result['dimensions'] = self.get_image_dimensions(image_path)
            
        except Exception as e:
            self.logger.error(f"提取图片信息失败: {str(e)}")
            raise
        
        return result


def main():
    """测试函数"""
    extractor = ImageExtractor()
    
    # 设置日志
    logging.basicConfig(level=logging.INFO)
    
    # 测试图片路径（需要替换为实际路径）
    test_image = "test.jpg"
    
    if os.path.exists(test_image):
        try:
            info = extractor.extract_all_info(test_image)
            print(json.dumps(info, indent=2, ensure_ascii=False))
        except Exception as e:
            print(f"错误: {str(e)}")
    else:
        print(f"测试图片不存在: {test_image}")


if __name__ == "__main__":
    main()
EOF
    
    if [ $? -eq 0 ]; then
        log_success "extract_info.py文件更新完成"
    else
        log_error "extract_info.py文件更新失败"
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
    
    # 测试函数
    extractor = ImageExtractor()
    test_obj = {'test': 'value', 'number': 123}
    result = make_json_serializable(test_obj)
    print('✓ JSON序列化函数工作正常')
    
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
        log_warning "服务健康检查失败"
    fi
}

# 主函数
main() {
    echo
    echo "========================================"
    echo "强制更新脚本 - 修复JSON序列化问题"
    echo "========================================"
    echo
    
    # 进入项目目录
    cd "$APP_DIR"
    
    # 1. 强制更新文件
    update_extract_info
    
    echo
    
    # 2. 验证修复
    verify_fix
    
    echo
    
    # 3. 重启服务
    restart_service
    
    echo
    echo "========================================"
    log_success "强制更新完成！"
    echo
    echo "现在可以重新测试图片上传:"
    echo "curl -X POST -F \"image=@/path/to/image.jpg\" http://60.205.165.40:5000/extract"
    echo "========================================"
}

# 执行主函数
main "$@"
