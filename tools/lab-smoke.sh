#!/bin/bash
# Run inside the lab Docker image with /p9, /rescue and /lab-key mounted read-only.
set -eu
umask 077
work=$(mktemp -d)
vm_pid=
cleanup() {
    if [ -n "$vm_pid" ]; then kill "$vm_pid" 2>/dev/null || :; wait "$vm_pid" 2>/dev/null || :; fi
    rm -rf "$work"
}
trap cleanup EXIT
cd "$work"
kernel=$(find /boot -name 'vmlinuz-*' | head -1)
initrd=$(find /boot -name 'initrd.img-*' | head -1)
test -n "$kernel"
test -n "$initrd"
set -o pipefail
gzip -dc /p9/M8273-p9.ext4.gz | dd of=root.ext4 bs=1M iflag=fullblock conv=sparse status=none
expected=$(sed -n 's/^raw_sha256=//p' /p9/BUILD-INFO.txt)
echo "$expected  root.ext4" | sha256sum -c -
qemu-system-aarch64 -M virt -cpu cortex-a53 -m 768 -display none -monitor none \
    -serial file:serial.log -kernel "$kernel" -initrd "$initrd" \
    -append 'console=ttyAMA0 root=/dev/vda rootfstype=ext4 rootwait ro net.ifnames=0' \
    -drive file=root.ext4,format=raw,if=virtio -snapshot \
    -netdev user,id=lan,hostfwd=tcp:127.0.0.1:2222-:22 -device virtio-net-pci,netdev=lan,romfile= -device virtio-rng-pci &
vm_pid=$!
for attempt in $(seq 1 90); do
    if grep -qs 'M8273 wired lease ' serial.log && ssh-keyscan -T 1 -p 2222 -t ed25519 127.0.0.1 >known_hosts 2>/dev/null; then
        break
    fi
    if ! kill -0 "$vm_pid" 2>/dev/null; then break; fi
    sleep 2
done
if [ ! -s known_hosts ]; then tail -60 serial.log; exit 1; fi
fingerprint=$(ssh-keygen -lf known_hosts -E sha256 | awk '{print $2}')
grep -F 'M8273 SSH fingerprint' serial.log | grep -F "$fingerprint"
cp /lab-key key
chmod 0600 key
ssh -F /dev/null -p 2222 -i key -o BatchMode=yes -o IdentitiesOnly=yes \
    -o StrictHostKeyChecking=yes -o UserKnownHostsFile="$PWD/known_hosts" root@127.0.0.1 \
    'set -eu; test "$(hostname)" = cm201-m8273; test "$(dpkg --print-architecture)" = arm64; findmnt /; cat /etc/debian_version'
kill "$vm_pid"
wait "$vm_pid" || :
vm_pid=
mkfifo ram-input
exec 5<>ram-input
timeout 120 qemu-system-aarch64 -M virt -cpu cortex-a53 -m 256 -display none -monitor none \
    -net none -serial stdio -kernel "$kernel" -initrd /rescue/M8273-rescue.cpio \
    -append 'console=ttyAMA0 rdinit=/init' -no-reboot <&5 >ram.log 2>&1 &
vm_pid=$!
for attempt in $(seq 1 55); do
    if grep -q 'M8273 RAM rescue ready' ram.log; then break; fi
    if ! kill -0 "$vm_pid" 2>/dev/null; then break; fi
    sleep 2
done
grep -F 'M8273 RAM rescue ready' ram.log || { tail -60 ram.log; exit 1; }
printf '%s\n' 'm8273-preflight; echo PREFLIGHT_RC=$?' >&5
for attempt in $(seq 1 10); do
    if grep -q '^PREFLIGHT_RC=1' ram.log; then break; fi
    sleep 1
done
grep -F '设备树与已验证 SoC 不符' ram.log
grep '^PREFLIGHT_RC=1' ram.log
