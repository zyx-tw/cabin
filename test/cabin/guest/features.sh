# SPDX-License-Identifier: MIT
# Copyright (C) 2026 zyx-tw/cabin contributors
# features: one check per kernel feature cabin adds, with only the tools
# the Debian image ships (no apt, no downloads), so it runs in a minute.
# The other suites run the software on top (Docker, k3s, Talos, LVM, ...).

# networking
r ipv6 sh -c 'ip -6 addr show lo | grep -q "::1"'
r bridge sh -c 'ip link add br0 type bridge && ip link set br0 up && test -d /proc/sys/net/bridge'
r netns-veth sh -c 'ip netns add n1 && ip link add v0 type veth peer name v1 && ip link set v1 netns n1 && ip link set v0 master br0 && ip link set v0 up'
r vxlan sh -c 'ip link add vx0 type vxlan id 42 dstport 4789 dev v0'
r vlan sh -c 'ip link add link v0 name v0.10 type vlan id 10'
r macvlan-ipvlan sh -c 'ip link add d1 type dummy && ip link add mv0 link d1 type macvlan mode bridge && ip link add d2 type dummy && ip link add iv0 link d2 type ipvlan mode l2'
r wireguard sh -c 'ip link add wg0 type wireguard'
r tunnels sh -c 'ip link add t1 type ipip local 10.9.0.1 remote 10.9.0.2 && ip link add t2 type gre local 10.9.0.1 remote 10.9.0.2 && ip link add t3 type sit local 10.9.0.1 remote 10.9.0.2'
r bond sh -c 'ip link add cbond type bond mode active-backup'
r tuntap sh -c 'ip tuntap add tap0 mode tap'
r tc sh -c 'tc qdisc add dev v0 root handle 1: htb && tc qdisc del dev v0 root && tc qdisc add dev v0 root netem delay 10ms && tc qdisc del dev v0 root'
r sctp sh -c 'test -e /proc/net/sctp'
# netfilter (the userland tools come from apt: the net, docker and k3s suites)
r conntrack sh -c 'test -e /proc/sys/net/netfilter/nf_conntrack_max'
r br-netfilter sh -c 'test -e /proc/sys/net/bridge/bridge-nf-call-iptables'
r ipvs sh -c 'test -e /proc/net/ip_vs'
r xtables sh -c 'test -e /proc/net/ip_tables_matches && grep -qw nfacct /proc/net/ip_tables_matches && grep -qw conntrack /proc/net/ip_tables_matches'
# cgroups and namespaces
r cgroup-controllers sh -c 'for c in cpu cpuset memory io pids; do grep -qw $c /sys/fs/cgroup/cgroup.controllers || { echo no $c; exit 1; }; done'
r cgroup-delegated sh -c 'for c in cpu memory pids; do grep -qw $c /sys/fs/cgroup/cgroup.subtree_control || { echo not delegated: $c; exit 1; }; done'
r cgroup-limits sh -c 'mkdir /sys/fs/cgroup/cabin-t && echo "50000 100000" > /sys/fs/cgroup/cabin-t/cpu.max && echo 64M > /sys/fs/cgroup/cabin-t/memory.max && rmdir /sys/fs/cgroup/cabin-t'
r namespaces sh -c 'unshare -C -p -f -n -u -i -m --mount-proc true'
r userns sh -c 'unshare -U -r id -u | grep -qx 0'
# storage
r filesystems sh -c 'for f in xfs btrfs exfat vfat squashfs nfs4 overlay; do grep -qw $f /proc/filesystems || { echo no $f; exit 1; }; done'
r device-mapper sh -c 'test -e /dev/mapper/control || grep -qw device-mapper /proc/misc'
r md sh -c 'test -e /proc/mdstat'
r zram sh -c 'zramctl --find --size 16M >/dev/null'
r io_uring sh -c 'grep -q io_uring /proc/kallsyms 2>/dev/null || test -e /proc/sys/kernel/io_uring_disabled'
# security
r lsm sh -c 'mountpoint -q /sys/kernel/security || mount -t securityfs securityfs /sys/kernel/security; for l in apparmor landlock yama; do grep -qw $l /sys/kernel/security/lsm || { echo no $l; exit 1; }; done'
r audit sh -c 'test -e /proc/self/loginuid'
