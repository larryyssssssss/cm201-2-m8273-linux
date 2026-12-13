#!/bin/sh
set -eu
if [ "$#" -ne 2 ]; then
    echo "用法: sh tools/build-p9.sh SSH公钥文件 空输出目录" >&2
    exit 2
fi
project=$(CDPATH='' cd -- "$(dirname "$0")/.." && pwd)
public_key=$(CDPATH='' cd -- "$(dirname "$1")" && printf '%s/%s' "$PWD" "$(basename "$1")")
mkdir -p "$2"
output=$(CDPATH='' cd -- "$2" && pwd)
test -f "$public_key"
docker build --platform linux/arm64 --target builder -t m8273-p9:local "$project"
docker run --rm --platform linux/arm64 --network none \
    -e M8273_OUTPUT_OWNER="$(id -u):$(id -g)" \
    --mount "type=bind,source=$public_key,target=/key.pub,readonly" \
    --mount "type=bind,source=$output,target=/out" m8273-p9:local
