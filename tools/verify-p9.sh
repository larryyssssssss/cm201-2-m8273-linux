#!/bin/sh
set -eu
cd "${1:-.}"
shasum -a 256 -c SHA256SUMS
# Python 3 drains gzip to EOF and computes length and SHA-256 over raw bytes.
python3 - <<'PY'
import gzip
import hashlib
from pathlib import Path

info = dict(line.split("=", 1) for line in Path("BUILD-INFO.txt").read_text().splitlines()[:4])
digest = hashlib.sha256()
length = 0
with gzip.open("M8273-p9.ext4.gz", "rb") as image:
    header = image.read(2048)
    if header[1080:1082] != b"\x53\xef" or header[1144:1160].rstrip(b"\0") != b"CM201-DEBIAN":
        raise SystemExit("文件系统标记不符")
    digest.update(header)
    length += len(header)
    while chunk := image.read(4 << 20):
        length += len(chunk)
        if length > 6989807616:
            raise SystemExit("镜像比目标分区大")
        digest.update(chunk)
if length != 6989807616 or digest.hexdigest() != info["raw_sha256"]:
    raise SystemExit("裸镜像长度或摘要不符")
print(f"p9 文件校验通过: {length} 字节 {digest.hexdigest()}")
PY
