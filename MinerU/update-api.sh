#!/bin/sh
# 对原始转换器部署应用增量，保留私有配置、其他本地改动和现有进程。
set -eu
umask 077
if [ "$#" -ne 1 ]; then
    echo '用法  ./update-api.sh /path/to/MinerU' >&2
    exit 2
fi
here=$(CDPATH='' cd "$(dirname "$0")" && pwd)
cd "$1"
prefix=$(git rev-parse --show-prefix)
if [ ! -f projects/converter_gui/ocr.py ] || [ ! -f mineru/backend/analysis/pdf/standard_ocr.py ] ||
   [ -n "$prefix" ]; then
    echo '请指定已合入转换器的 MinerU 仓库根目录。' >&2
    exit 1
fi
# 不覆盖用户修改过的启动脚本和诊断工具。
for name in install-api.sh run-api.sh check-ocr.py; do
    if [ -L "$name" ] || { [ -e "$name" ] && ! cmp -s "$here/$name" "$name"; }; then
        echo "本机 $name 与更新包不同，请先核对改动。尚未写入文件。" >&2
        exit 1
    fi
done

delta="$here/ocr-retry.patch"
if git apply --reverse --check "$delta" 2>/dev/null; then
    echo '已包含 OCR 限速和重试修复。'
else
    git apply --check "$delta"
    git apply "$delta"
    echo '已更新 OCR 调用、自动恢复与回归测试。'
fi
for name in install-api.sh run-api.sh; do
    if [ ! -e "$name" ]; then
        install -m 755 "$here/$name" "$name"
    fi
done
if [ ! -e check-ocr.py ]; then
    install -m 644 "$here/check-ocr.py" check-ocr.py
fi
echo '配置和运行进程未改变。使用新代码前请先验证，确认原任务已下载后再重启。'
