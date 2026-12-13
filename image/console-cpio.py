"""Insert /dev/console immediately before the newc trailer."""
import sys
from pathlib import Path


def entry(name, mode, rmajor=0, rminor=0):
    name = name + b"\0"
    fields = (0, mode, 0, 0, 1, 0, 0, 0, 0, rmajor, rminor, len(name), 0)
    header = b"070701" + "".join(f"{x:08x}" for x in fields).encode() + name
    return header + bytes(-len(header) % 4)


data = Path(sys.argv[1]).read_bytes()
offset = 0
while data[offset:offset + 6] == b"070701":
    size = int(data[offset + 54:offset + 62], 16)
    namesize = int(data[offset + 94:offset + 102], 16)
    start = offset + 110
    if data[start:start + namesize] == b"TRAILER!!!\0":
        break
    offset = ((start + namesize + 3) & ~3) + ((size + 3) & ~3)
else:
    raise SystemExit("missing newc trailer")
Path(sys.argv[2]).write_bytes(
    data[:offset] + entry(b"dev/console", 0o20600, 5, 1) + entry(b"TRAILER!!!", 0)
)
