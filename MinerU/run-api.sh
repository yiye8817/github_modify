#!/bin/sh
set -eu
umask 077
cd "$(dirname "$0")"
# 仅当部署目录备有与当前内核精确匹配的用户态库时，为本进程启用。
if [ -r /sys/module/nvidia/version ]; then
    compat="$PWD/config/gpu-compat/$(cat /sys/module/nvidia/version)"
    if [ -f "$compat/libGLX_nvidia.so.0" ] && [ -f /usr/share/vulkan/icd.d/nvidia_icd.json ]; then
        export LD_LIBRARY_PATH="$compat${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
        export VK_DRIVER_FILES=/usr/share/vulkan/icd.d/nvidia_icd.json
    fi
fi
if [ -x runtime/bin/python3 ]; then
    unset MINERU_CONFIG
    export MINERU_HOME="$PWD/data"
    export MINERU_MODEL_BASE_DIR="$MINERU_HOME/models"
    export MINERU_MODEL_VLM_ENGINE="llama-cpp"
    exec "$PWD/runtime/bin/python3" -I -m projects.converter_gui.api --config config/api.json "$@"
fi
if [ ! -x .venv/bin/python ]; then
    echo '缺少 API 运行环境，请先在仓库根目录执行 ./install-api.sh。' >&2
    exit 1
fi
exec "$PWD/.venv/bin/python" -m projects.converter_gui.api "$@"
