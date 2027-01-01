#!/bin/sh
# 从当前工作区安装，保留现有虚拟环境、配置、密钥和已校验的模型。
set -eu
umask 077
cd "$(dirname "$0")"

usage() {
    echo '用法  ./install-api.sh [--with-gguf | --onnx-only]'
    echo '默认准备 ONNX 和本地 VLM 需要的 GGUF。只使用 Basic 或 Flash 时可选 --onnx-only。'
    echo '模型下载源由 MINERU_MODEL_SOURCE 指定，默认 modelscope，也可选 huggingface。'
}

if [ "$#" -gt 1 ]; then usage >&2; exit 2; fi
case "${1-}" in
    ''|--with-gguf) tier=standard ;;
    --onnx-only) tier=basic ;;
    -h|--help) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
esac

if ! command -v uv >/dev/null 2>&1; then
    echo '请先安装 uv 并将其加入 PATH，例如 pipx install uv。' >&2
    exit 1
fi
if [ ! -d .venv ]; then
    uv venv --python 3.12 .venv
fi
if [ ! -x .venv/bin/python ]; then
    echo '已有 .venv 但解释器不可用，请检查该目录或在新目录重新克隆。' >&2
    exit 1
fi
uv pip install --python "$PWD/.venv/bin/python" -e . -r projects/converter_gui/requirements-api.txt

.venv/bin/python - <<'PY'
import sys

from projects.converter_gui.convert import DEFAULT_CONFIG
from projects.converter_gui.ocr import ConversionError, load_profiles
from projects.converter_gui.package_config import read_config
from projects.converter_gui.runtime import LOCAL_CONFIG

try:
    if LOCAL_CONFIG.is_file():
        read_config(LOCAL_CONFIG)
        print("已校验 config/api.json 的结构。")
    else:
        profiles = load_profiles(DEFAULT_CONFIG) if DEFAULT_CONFIG.is_file() else {}
        if "paddle" in profiles:
            print("将沿用原有接口文档。")
        else:
            print("未配置自研 OCR，可使用 basic / flash。配置模板见 projects/converter_gui/api.example.json。")
except ConversionError as exc:
    sys.exit(str(exc))
PY

# Standard 使用本地 GGUF，MiMo 只在本地视觉失败时按需调用。
set -- --tier "$tier" --small-backend onnx --vlm-engine llama-cpp
if ! .venv/bin/mineru-kit models verify "$@"; then
    if [ "${MINERU_MODEL_SOURCE:-}" = local ]; then
        echo '本地模型校验未通过。请补齐模型，或指定 MINERU_MODEL_SOURCE=modelscope 后重新安装。' >&2
        exit 1
    fi
    .venv/bin/mineru-kit models download "$@" --source "${MINERU_MODEL_SOURCE:-modelscope}"
    .venv/bin/mineru-kit models verify "$@"
fi
echo '安装完成。执行 ./run-api.sh 启动服务，默认端口 18000。'
