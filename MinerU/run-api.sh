#!/bin/sh
set -eu
umask 077
cd "$(dirname "$0")"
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
