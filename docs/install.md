# 构建和安装 Debian p9

这份流程面向已经有兼容 64 位 Linux 引导链的 M8273。原厂 Android 用户先读[原厂系统入口](stock.md)。目录中的构建产物分属两个用途。M8273-p9.ext4.gz 是第 9 分区的文件系统，M8273-rescue.cpio 是临时启动到 RAM 的救援系统。引导器和内核由用户自己的设备提供。

## 准备与构建

准备[硬件和连接材料](hardware.md)、一只空闲 U 盘、支持 Linux ARM64 容器的 Docker、Python 3、OpenSSH。U 盘需要能存单个约 6.5 GiB 裸文件，用 ext4 或救援内核已验证能识别的文件系统。FAT32 的单文件大小有限。加上整盘备份和回读副本，准备至少 24 GiB 外部空间。

macOS 或 Linux，在项目目录执行。已有专用 Ed25519 密钥就使用其公钥。私钥只留在电脑。

```sh
ssh-keygen -t ed25519 -f ~/.ssh/m8273-admin
sh tools/build-p9.sh ~/.ssh/m8273-admin.pub dist/p9
sh tools/verify-p9.sh dist/p9
sh tools/build-rescue.sh dist/rescue
(cd dist/rescue && shasum -a 256 -c RESCUE-SHA256SUMS)
```

镜像从锁定摘要的 Debian 基础镜像及 Debian 软件源构建，生成软件包版本清单和裸镜像 SHA-256。软件仓库的更新与 ext4 UUID 会造成不同构建的摘要不同，用本次构建的清单校验。构建器只接收一个公钥，系统首次启动生成 SSH 主机密钥。首版通过有线 DHCP 管理，无线驱动需另行匹配和验证。

## 试启动、备份和写入

1. 收集本机当前串口、引导参数和分区表。先验证有独立于 eMMC 根分区的可用 RAM 环境，参见[救援](recovery.md)。
2. 按救援说明备份该台设备，至少有整份 eMMC 用户区、可访问的 boot0/boot1 及写前 p9，保存长度和 SHA-256。只有能在另一台电脑读回且与板端比对一致，才继续。无法读取引导区时如实记录，完整原厂回退能力需要另行验证。
3. 在电脑上解压成 U 盘上的 `M8273-p9.ext4`，验证裸文件为 6,989,807,616 字节，摘要与 `BUILD-INFO.txt` 的 raw_sha256 完全相同。再验证 U 盘已安全卸载并在板端按只读方式挂载。不要格式化存着备份的盘。
4. 进入 RAM 救援后执行 `m8273-preflight`。它只查 ARM64、设备树、目标几何及 eMMC 是否挂载。另需人工确认丝印 M8273、已验证兼容的引导与内核，以及独立的回退备份。确认没有其他进程访问 eMMC，且没有正在运行的安装器或自动挂载器。
5. 下列命令只适用于通过上述检查、同意覆盖 p9、且 U 盘已只读挂载在 `/mnt/backup` 的设备。交互 shell 要逐行检查。若任一结果不符，停在 RAM 环境。

```sh
m8273-preflight &&
test "$(wc -c < /mnt/backup/M8273-p9.ext4)" -eq 6989807616 &&
sha256sum /mnt/backup/M8273-p9.ext4
```

手动核对裸镜像摘要后才写入。保留串口日志，电源稳定，写完不要立即重新上电。

```sh
dd if=/mnt/backup/M8273-p9.ext4 of=/dev/mmcblk0p9 bs=4M &&
sync &&
sha256sum /dev/mmcblk0p9
```

回读 SHA-256 必须与 build-info 中的 raw_sha256 相同。若因启动参数暂未切回磁盘，先在串口确认实际 `bootcmd` 和原参数。已验证样机需要原分区定义、`root=/dev/mmcblk0p9 rootfstype=ext4 rootwait ro` 与 `initcall_blacklist=HI_DRV_LoadModules`。首次只在内存调整，启动和回退都验证后再决定是否持久化，不套用他人 p2 镜像。

## 首次登录

接网线，从串口读 `M8273 wired lease` 和 `M8273 SSH fingerprint`。电脑端取得候选公钥，核对 SHA-256 指纹与本次串口输出完全一致后再将候选公钥追加到专用 known_hosts 文件。

```sh
IP=替换为实际盒子地址
ssh-keyscan -t ed25519 "$IP" > candidate.known_hosts
ssh-keygen -lf candidate.known_hosts -E sha256
# 完成串口指纹比对后登录
ssh -i ~/.ssh/m8273-admin -o IdentitiesOnly=yes -o StrictHostKeyChecking=yes \
    -o UserKnownHostsFile="$PWD/candidate.known_hosts" "root@$IP"
```

用 `findmnt /` 和 `uname -rm` 复核根分区、内核及架构。先测试可重复有线启动，再根据实测 SDIO ID 准备与设备内核 ABI 匹配的驱动、固件及本机 Wi-Fi 配置。当前镜像未集成这些厂商组件。

## 在电脑复验

可选 ARM64 QEMU 验证只在本机容器中运行，使用独立测试密钥，虚拟机磁盘写入使用临时快照。构建参数、挂载目录和镜像文件日后可以按实际路径替换。

```sh
mkdir -p _draft
ssh-keygen -t ed25519 -N '' -f _draft/m8273-test
sh tools/build-p9.sh _draft/m8273-test.pub _draft/test-p9
sh tools/build-rescue.sh _draft/test-rescue
docker build --platform linux/arm64 --target lab -t m8273-lab:local .
docker run --rm --network none \
  --mount "type=bind,source=$PWD/_draft/test-p9,target=/p9,readonly" \
  --mount "type=bind,source=$PWD/_draft/test-rescue,target=/rescue,readonly" \
  --mount "type=bind,source=$PWD/_draft/m8273-test,target=/lab-key,readonly" \
  --mount "type=bind,source=$PWD/tools/lab-smoke.sh,target=/smoke,readonly" \
  m8273-lab:local bash /smoke
```

验证器使用 Debian ARM64 的 QEMU virt 内核独立启动两种镜像。它核对镜像摘要、串口与 SSH 主机密钥指纹、DHCP 和 ARM64 登录，再确认 RAM 救援能拒绝不匹配的虚拟板。这套验证不能替代海思引导、旧内核或实体 eMMC 的安装与回退试验。
