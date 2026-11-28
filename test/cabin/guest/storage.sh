# SPDX-License-Identifier: MIT
# Copyright (C) 2026 zyx-tw/cabin contributors
# Storage: LVM, RAID, LUKS, file systems, NFS, io_uring, zram.
need lvm2 mdadm cryptsetup xfsprogs btrfs-progs squashfs-tools dosfstools exfatprogs nfs-kernel-server nfs-common acl fio e2fsprogs fdisk
cd /tmp
# No udev in the guest: LVM creates its device nodes itself.
mkdir -p /etc/lvm && printf 'activation {\n\tudev_sync = 0\n\tudev_rules = 0\n}\n' > /etc/lvm/lvmlocal.conf
for i in 0 1 2 3; do truncate -s 512M d$i.img; losetup /dev/loop$i d$i.img; done
mkdir -p /m/lv /m/x /m/b /m/s /m/v /m/n /srv/e
r lvm sh -c 'pvcreate -q /dev/loop0 && vgcreate -q vg /dev/loop0 && lvcreate -q -y -L 100M -n lv vg && mkfs.ext4 -q /dev/vg/lv && mount /dev/vg/lv /m/lv && echo ok > /m/lv/f && lvcreate -q -y -s -L 20M -n snap vg/lv && umount /m/lv'
r mdadm sh -c 'mdadm --create -q --run /dev/md0 -l1 -n2 /dev/loop1 /dev/loop2 --metadata=1.2 && grep -q md0 /proc/mdstat && mdadm --stop /dev/md0 >/dev/null'
r luks-xfs sh -c 'echo pw | cryptsetup -q luksFormat --pbkdf pbkdf2 --pbkdf-force-iterations 1000 /dev/loop3 - && echo pw | cryptsetup open /dev/loop3 c --key-file - && mkfs.xfs -q /dev/mapper/c && mount /dev/mapper/c /m/x && echo ok > /m/x/f && umount /m/x && cryptsetup close c'
r btrfs sh -c 'wipefs -qa /dev/loop1 && mkfs.btrfs -q -f /dev/loop1 && mount /dev/loop1 /m/b && btrfs subvolume create /m/b/sv >/dev/null && btrfs subvolume snapshot /m/b/sv /m/b/s2 >/dev/null && umount /m/b'
r squashfs sh -c 'mkdir -p /tmp/sq && echo hi > /tmp/sq/a && mksquashfs /tmp/sq /tmp/sq.img -quiet -noappend && mount -o loop /tmp/sq.img /m/s && grep -q hi /m/s/a && umount /m/s'
r vfat sh -c 'wipefs -qa /dev/loop2 && mkfs.vfat /dev/loop2 >/dev/null && mount /dev/loop2 /m/v && touch /m/v/A && umount /m/v'
r exfat sh -c 'mkfs.exfat /dev/loop2 >/dev/null && mount -t exfat /dev/loop2 /m/v && touch /m/v/B && umount /m/v'
r acl sh -c 'touch /tmp/af && setfacl -m u:user:r /tmp/af && getfacl /tmp/af | grep -q user:user'
r nfs4 sh -c 'truncate -s 64M /tmp/nfs.img && mkfs.ext4 -q -F /tmp/nfs.img && mount -o loop /tmp/nfs.img /srv/e && echo n > /srv/e/f && echo "/srv/e 127.0.0.1(rw,no_root_squash,fsid=0)" > /etc/exports && (mountpoint -q /proc/fs/nfsd || mount -t nfsd nfsd /proc/fs/nfsd) && (rpcbind 2>/dev/null; true) && exportfs -ra && rpc.nfsd 2 && rpc.mountd && timeout 30 mount -t nfs4 127.0.0.1:/ /m/n && grep -q n /m/n/f && umount /m/n'
r io_uring sh -c 'fio --name=t --filename=/tmp/fio --size=4M --rw=randwrite --bs=4k --ioengine=io_uring --minimal >/dev/null'
r zram sh -c 'grep -q zram /proc/swaps || { echo 64M > /sys/block/zram0/disksize && mkswap /dev/zram0 >/dev/null && swapon /dev/zram0; }; grep -q zram /proc/swaps'
r partitions sh -c 'truncate -s 64M /tmp/p.img && printf "label: gpt\n,32M\n,\n" | sfdisk -q /tmp/p.img && L=$(losetup -Pf --show /tmp/p.img) && sleep 1 && test -e ${L}p2'
