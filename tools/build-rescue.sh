#!/bin/sh
set -eu
[ "$#" -eq 1 ] || { echo '用法: sh tools/build-rescue.sh 空输出目录' >&2; exit 2; }
project=$(CDPATH='' cd -- "$(dirname "$0")/.." && pwd)
mkdir -p "$1"
output=$(CDPATH='' cd -- "$1" && pwd)
docker build --platform linux/arm64 --target builder -t m8273-p9:local "$project"
docker run --rm --platform linux/arm64 --network none \
    -e M8273_OUTPUT_OWNER="$(id -u):$(id -g)" \
    --mount "type=bind,source=$output,target=/out" \
    --entrypoint /bin/sh m8273-p9:local /usr/local/bin/make-rescue
