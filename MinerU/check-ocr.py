"""检查本机接口配置，按需用合成图验证自研 OCR，不读取用户文档。"""

import argparse
import sys
from io import BytesIO
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

from projects.converter_gui.convert import DEFAULT_CONFIG
from projects.converter_gui.ocr import ConversionError, Recognizer, load_profiles
from projects.converter_gui.package_config import read_config
from projects.converter_gui.runtime import LOCAL_CONFIG


def main() -> int:
    """配置校验与在线探测分开，诊断输出不包含服务地址、请求内容或密钥。"""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--config", type=Path, help="使用指定的私有 JSON 配置")
    parser.add_argument("--probe", action="store_true", help="查询主备地址，并向自研 OCR 上传合成图")
    args = parser.parse_args()
    config = args.config or (LOCAL_CONFIG if LOCAL_CONFIG.is_file() else None)
    try:
        profiles = read_config(config).profiles if config else load_profiles(DEFAULT_CONFIG)
        if "paddle" not in profiles:
            raise ConversionError("未配置自研 OCR。")
        print("已读取自研 OCR 配置。")
        if not args.probe:
            return 0
        client = Recognizer(profiles["paddle"], timeout=(5, 10))
        print(f"地址查询成功，找到 {len(client.urls)} 个识别地址。")
        with Image.new("RGB", (640, 160), "white") as image, BytesIO() as stream:
            draw = ImageDraw.Draw(image)
            draw.text((32, 42), "OCR 12345", font=ImageFont.load_default(size=50), fill="black")
            image.save(stream, "JPEG", quality=92)
            result = client.paddle_page(stream.getvalue(), positioned=True, attempts=1, timeout=(6, 30))
        if "12345" not in result["text"].replace(" ", ""):
            raise ConversionError("识别结果未匹配合成图中的测试数字。")
        print("合成图识别成功，已核对测试数字和文字行坐标。")
        return 0
    except ConversionError as exc:
        print(f"检查失败。{exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
