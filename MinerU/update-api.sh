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
upgrade_launcher=no
for name in install-api.sh run-api.sh check-ocr.py; do
    if [ "$name" = run-api.sh ] && [ -f "$name" ] && [ ! -L "$name" ] &&
       [ "$(git hash-object "$name")" = dcba57e07e77e48e33062ef840a5038ddcfc3912 ]; then
        upgrade_launcher=yes
        continue
    fi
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

# 设备补丁基于本地视觉补丁，已安装新版时旧补丁的上下文可能已改变。
set --
if ! git apply --reverse --check "$here/ocr-retry.patch" 2>/dev/null; then
    set -- "$@" "$here/ocr-retry.patch"
fi
if ! git apply --reverse --check "$here/device-split.patch" 2>/dev/null; then
    if ! git apply --reverse --check "$here/local-vision.patch" 2>/dev/null; then
        set -- "$@" "$here/local-vision.patch"
    fi
    set -- "$@" "$here/device-split.patch"
fi
if [ "$#" -gt 0 ]; then
    # 将连续修改同一源文件的补丁放进一次 git apply，一起检查、一起写入。
    series=$(mktemp)
    trap 'rm -f -- "$series"' EXIT
    cat "$@" > "$series"
    git apply --check "$series"
    git apply "$series"
    echo '已应用 OCR、视觉识别或设备选择增量。'
else
    echo '已包含纯 OCR、在线补识别和独立选卡支持。'
fi
if [ "$upgrade_launcher" = yes ]; then
    install -m 755 "$here/run-api.sh" run-api.sh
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
