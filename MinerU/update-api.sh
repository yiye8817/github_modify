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
# 只有已知的原版安装器可以被新版替换，保留用户改动。
upgrade_installer=no
for name in install-api.sh run-api.sh check-ocr.py; do
    if [ "$name" = install-api.sh ] && [ -f "$name" ] && [ ! -L "$name" ] &&
       [ "$(git hash-object "$name")" = 4a1624c1c9abd892f90dd3118212b0fbb910a81b ]; then
        upgrade_installer=yes
        continue
    fi
    if [ -L "$name" ] || { [ -e "$name" ] && ! cmp -s "$here/$name" "$name"; }; then
        echo "本机 $name 与更新包不同，请先核对改动。尚未写入文件。" >&2
        exit 1
    fi
done

# 两个补丁修改不同文件，先检查全部增量，避免冲突导致只更新一半。
set --
for delta in "$here/ocr-retry.patch" "$here/local-vision.patch"; do
    if ! git apply --reverse --check "$delta" 2>/dev/null; then
        set -- "$@" "$delta"
    fi
done
if [ "$#" -gt 0 ]; then
    git apply --check "$@"
    git apply "$@"
    echo '已应用缺少的 OCR 或本地视觉增量。'
else
    echo '已包含 OCR 限速和本地视觉优先修复。'
fi
if [ "$upgrade_installer" = yes ]; then
    install -m 755 "$here/install-api.sh" install-api.sh
fi
for name in install-api.sh run-api.sh; do
    if [ ! -e "$name" ]; then
        install -m 755 "$here/$name" "$name"
    fi
done
if [ ! -e check-ocr.py ]; then
    install -m 644 "$here/check-ocr.py" check-ocr.py
fi
echo '请执行 ./install-api.sh 校验本地模型。配置和运行进程未改变。使用新代码前请先验证，确认原任务已下载后再重启。'
