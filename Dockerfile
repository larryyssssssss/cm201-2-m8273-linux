ARG DEBIAN_BASE=debian@sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e
FROM ${DEBIAN_BASE} AS target
RUN apt-get update && apt-get install -y --no-install-recommends \
      busybox-static openssh-server iproute2 ca-certificates kmod usbutils curl \
    && rm -rf /var/lib/apt/lists/* /etc/ssh/ssh_host_* /root/.ssh \
      /var/log/* /var/cache/apt/archives/*.deb
COPY image/init /usr/local/sbin/m8273-init
COPY image/lease /usr/local/sbin/m8273-lease
COPY image/inittab /etc/inittab
COPY image/sshd_config /etc/ssh/sshd_config
RUN chmod 0755 /usr/local/sbin/m8273-init /usr/local/sbin/m8273-lease \
    && ln -sf /usr/bin/busybox /sbin/init \
    && truncate -s 0 /etc/machine-id \
    && printf 'LABEL=CM201-DEBIAN / ext4 defaults,noatime,errors=remount-ro 0 1\n' > /etc/fstab

FROM ${DEBIAN_BASE} AS builder
RUN apt-get update && apt-get install -y --no-install-recommends \
      e2fsprogs openssh-client cpio python3-minimal && rm -rf /var/lib/apt/lists/*
COPY --from=target / /rootfs/
COPY image/make-p9 image/make-rescue image/ram-init image/ram-check image/console-cpio.py /usr/local/bin/
ENTRYPOINT ["/bin/sh", "/usr/local/bin/make-p9"]

FROM ${DEBIAN_BASE} AS lab
RUN apt-get update && apt-get install -y --no-install-recommends \
      qemu-system-arm linux-image-arm64 openssh-client curl e2fsprogs \
    && rm -rf /var/lib/apt/lists/*
