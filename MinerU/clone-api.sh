#!/bin/sh
# 新部署从本机私有安装包读取基础补丁，公开仓库只保存不含接口的增量。
set -eu
umask 077
if [ "$#" -ne 2 ]; then
    echo '用法  ./clone-api.sh /path/to/MinerU-API-source-kit /path/to/new/MinerU' >&2
    exit 2
fi
here=$(CDPATH='' cd "$(dirname "$0")" && pwd)
kit=$(CDPATH='' cd "$1" && pwd)
target=$2
if [ -e "$target" ] || [ -L "$target" ]; then
    echo '目标目录已存在。更新已有部署请执行 update-api.sh。' >&2
    exit 1
fi
if [ ! -s "$kit/converter.patch" ] || ! cmp -s "$kit/base-revision" "$here/base-revision"; then
    echo '缺少私有基础补丁或上游版本不匹配，请检查轻量包目录。' >&2
    exit 1
fi

base=$(cat "$here/base-revision")
remote=${MINERU_REPO:-https://github.com/opendatalab/MinerU.git}
git clone --depth 1 --no-checkout --single-branch --branch master -- "$remote" "$target"
cd "$target"
if ! git cat-file -e "$base^{commit}" 2>/dev/null; then
    git fetch --depth 1 origin "$base"
fi
git switch --no-track -c converter-api "$base"
git apply --check "$kit/converter.patch"
git apply "$kit/converter.patch"
"$here/update-api.sh" "$PWD"

# 私有配置只复制到新仓库的忽略目录，不加入暂存区或提交。
if [ -f "$kit/config/api.json" ]; then
    git check-ignore -q config/api.json
    mkdir -m 700 config
    install -m 600 "$kit/config/api.json" config/api.json
fi
printf '已准备 %s。核对本机配置后执行 ./install-api.sh 和 ./run-api.sh。\n' "$target"
