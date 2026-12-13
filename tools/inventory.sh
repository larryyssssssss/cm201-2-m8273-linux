#!/bin/sh
# Read only the fields needed to compare a Linux host with the tested board.
set -eu

sysfs=${CM201_SYSFS_ROOT:-/sys}

show_field() {
    if [ -r "$2" ]; then
        value=$(tr '\000' ' ' < "$2")
        printf '%s=%s\n' "$1" "${value% }"
    fi
}

printf 'kernel=%s\narchitecture=%s\n' "$(uname -r)" "$(uname -m)"
show_field model "$sysfs/firmware/devicetree/base/model"
show_field compatible "$sysfs/firmware/devicetree/base/compatible"

for disk in "$sysfs"/block/mmcblk*; do
    [ -r "$disk/device/type" ] || continue
    [ "$(cat "$disk/device/type")" = MMC ] || continue
    name=${disk##*/}
    show_field "$name.sectors_512" "$disk/size"
    for partition in "$disk"/"$name"p*; do
        [ -r "$partition/partition" ] || continue
        show_field "${partition##*/}.start_512" "$partition/start"
        show_field "${partition##*/}.sectors_512" "$partition/size"
    done
done

for device in "$sysfs"/bus/sdio/devices/*; do
    [ -r "$device/vendor" ] && [ -r "$device/device" ] || continue
    printf 'sdio=%s:%s\n' "$(cat "$device/vendor")" "$(cat "$device/device")"
done
