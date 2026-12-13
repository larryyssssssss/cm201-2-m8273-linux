# RAM 救援、备份与回退

| 串口和启动表现 | 先处理什么 |
| --- | --- |
| 能出 Linux 日志、p9 挂载失败或无法 SSH | 确认原引导器和内核可用。优先启 RAM 救援，用本机的 p9 备份回退 |
| 有 Bootrom 和引导提示符，但启动参数、内核或分区表异常 | 保留串口日志，查对应本机备份，先核对是参数、内核还是布局损坏 |
| 只有 Bootrom、无可用提示符 | 依赖与 REG、SoC、安全配置和存储匹配的厂商串口恢复工具。当前项目的 p9 文件和 CPIO 无法独立修复这一层 |
| 完全无输出 | 先核对电源和 TTL 接线、逻辑电平、串口设置，再用可靠模块复查。仍无输出时停止盲刷 |

## 救援包的启动边界

`M8273-rescue.cpio` 是未压缩 newc initramfs，启动后在**实体串口**进入本地管理员 shell，无远程服务且不自动挂载 eMMC。需配合有 initramfs 支持的兼容 ARM64 内核。QEMU 使用标准 ARM64 内核做验证。

以下为已记录的**样机 RAM 传输方法**。此 CPIO 是新构建的，尚未在物理板上重走这一整段。仅在 `fastboot#` 及 bootcmd、FIP 摘要与样机吻合时，作为高级用户试跑参考，其他设备应使用自己的已验证手段。

1. 按[串口接线](hardware.md)先捕获启动日志。样机用 Ctrl+C 进入 `fastboot#`。保存 `printenv bootcmd bootargs bootargs_1G`，尤其是原 p9 分区参数。样机 bootcmd 为 `mmc read 0 0x1FFFFC0 0x7000 0x14000;bootm 0x1FFFFC0`。
2. 只执行前半段读盘命令，串口应显示读成功。执行 `crc32 1ffffc0 1815b4a`，已验证样机读到 `5731ac3b`。不一致不要用下述地址。电脑核对 CPIO SHA-256，计算文件十六进制长度和 CRC32。
3. 长度必须大于零且不超过 `0xb00000`。在样机用 `loady 3900000`，串口终端以 YMODEM **二进制**发 CPIO，之后用 `crc32 3900000 文件长度十六进制` 核对电脑计算的 CRC32。
4. 仅临时设置启动参数，示例为 `model=mv200 console=ttyAMA0,115200 root=/dev/ram0 ro rdinit=/init initcall_blacklist=HI_DRV_LoadModules initrd=0x3900000,0x实际文件长度`。若读不到分区表，核对本机原 `blkdevparts=` 所描述的布局及可用性。读回 `printenv bootargs` 后再执行 `bootm 0x1FFFFC0`。不要执行 `saveenv`。看见 `M8273 RAM rescue ready` 才进入下面流程。
5. 执行 `m8273-preflight`。任何不匹配请采集只读日志，别把检查成功当成已经核对了所有上电参数。

在电脑端可这样计算串口发送核对值，CRC32 用来检查传输，SHA-256 用来确认文件。

```sh
python3 - dist/rescue/M8273-rescue.cpio <<'PYCODE'
import hashlib
from pathlib import Path
import sys
import zlib

payload = Path(sys.argv[1]).read_bytes()
print(f"length=0x{len(payload):x}")
print(f"crc32={zlib.crc32(payload):08x}")
print(f"sha256={hashlib.sha256(payload).hexdigest()}")
PYCODE
```

## 写入前备份

通过串口 `dmesg` 和容量确认哪个设备是自己的外部备份盘。手动挂载它到 `/mnt/backup`，检查位置与剩余空间。下面的输出文件必须是新文件。设备号仅适用于检查过的样机布局。仅当电源稳定、eMMC 无挂载和交换分区时操作。

```sh
m8273-preflight &&
test ! -e /mnt/backup/mmc-user.img &&
dd if=/dev/mmcblk0 of=/mnt/backup/mmc-user.img bs=4M &&
sync &&
sha256sum /dev/mmcblk0 /mnt/backup/mmc-user.img
```

两份摘要必须相同，长度应为 7,650,410,496 字节。再分别对 `/dev/mmcblk0p9` 与可读取的 `/dev/mmcblk0boot0`、`/dev/mmcblk0boot1` 使用相同的读备份和回读方法，各保存独立文件、设备名、长度及摘要。boot 分区读不到时记为缺失。备份及分区表可能包含设备私密配置，单独保管。完成后 `sync`，安全卸载并用电脑复验。

## 失败后回退

- **只写过 p9**。在同一台设备重新进入 RAM，读回本机的 p9 备份并核对 6,989,807,616 字节、写前摘要和布局。按[安装页的写入和回读方法](install.md)用 p9 备份文件替换新镜像，仍只写 p9。与本机写前摘要比对一致再启动。如果也改了启动参数，先临时恢复原参数，确认能启动再恢复持久设置。
- **改过分区表、内核或引导器**。用同一台的整盘及引导区备份和匹配的厂商恢复路径。先验证恢复工具能准确打开该设备、识别所写区域，以及还原后的读回能力。设备布局和备份内容未查清前不要用 `dd` 把整盘文件混写到 p9 或 boot 区域。
- **没有完整备份或 Bootrom 无法继续**。记录故障停在哪一层，走对应板型的厂商救援或专业维修。本仓只验证了可启动内核之上的恢复工具。
