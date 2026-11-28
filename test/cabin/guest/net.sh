# SPDX-License-Identifier: MIT
# Copyright (C) 2026 zyx-tw/cabin contributors
# Networking: IPv6, bridges, namespaces, traffic control, firewalls, VPN,
# load balancing, VLANs and tunnels.
need iproute2 iputils-ping nftables iptables wireguard-tools ipvsadm ipset conntrack
r ipv6 sh -c 'ping -6 -c1 -W2 ::1 >/dev/null'
r bridge sh -c 'ip link add br0 type bridge && ip link set br0 up && test -d /proc/sys/net/bridge'
r netns-veth sh -c 'ip netns add n1 && ip link add v0 type veth peer name v1 && ip link set v1 netns n1 && ip addr add 10.9.0.1/24 dev v0 && ip link set v0 up && ip -n n1 addr add 10.9.0.2/24 dev v1 && ip -n n1 link set v1 up && ping -c1 -W2 10.9.0.2 >/dev/null'
r netem sh -c 'tc qdisc add dev v0 root netem delay 200ms && ping -c1 -W3 10.9.0.2 | grep -E "time=(2[0-9]{2}|[3-9][0-9]{2})" && tc qdisc del dev v0 root'
r htb sh -c 'tc qdisc add dev v0 root handle 1: htb && tc class add dev v0 parent 1: classid 1:1 htb rate 1mbit && tc qdisc del dev v0 root'
r nft-inet sh -c 'nft add table inet t && nft add chain inet t c "{ type filter hook input priority 0; }" && nft add rule inet t c tcp dport 9 drop && nft list ruleset | grep -q "dport 9"'
r iptables-nat sh -c 'iptables -t nat -A POSTROUTING -s 10.9.0.0/24 -j MASQUERADE && iptables-legacy -t nat -A POSTROUTING -s 10.9.0.0/24 -j MASQUERADE'
r conntrack sh -c 'ping -c1 -W2 10.9.0.2 >/dev/null; conntrack -L 2>/dev/null | grep -q 10.9.0.2'
r ip6tables sh -c 'ip6tables -A INPUT -p tcp --dport 9 -j DROP'
r wireguard sh -c 'ip link add wg0 type wireguard && wg genkey > /tmp/wgk && wg set wg0 private-key /tmp/wgk listen-port 51820 && wg show wg0 | grep -q 51820'
r ipvs sh -c 'ipvsadm -A -t 10.9.0.1:80 -s rr && ipvsadm -a -t 10.9.0.1:80 -r 10.9.0.2:80 -m && ipvsadm -Ln | grep -q 10.9.0.2'
r ipset sh -c 'ipset create s hash:ip && ipset add s 1.2.3.4 && ipset test s 1.2.3.4'
r vlan sh -c 'ip link add link v0 name v0.10 type vlan id 10'
r macvlan sh -c 'ip link add d1 type dummy && ip link add mv0 link d1 type macvlan mode bridge && ip link add d2 type dummy && ip link add iv0 link d2 type ipvlan mode l2'
r vxlan sh -c 'ip link add vx0 type vxlan id 42 dstport 4789 dev v0'
r tuntap sh -c 'ip tuntap add tap0 mode tap && ip tuntap add tun0 mode tun'
r tunnels sh -c 'ip link add t1 type ipip local 10.9.0.1 remote 10.9.0.2 && ip link add t2 type gre local 10.9.0.1 remote 10.9.0.2 && ip link add t3 type sit local 10.9.0.1 remote 10.9.0.2 && ip -6 tunnel add t4 mode ip6ip6 local fd00::1 remote fd00::2'
r bond sh -c 'ip link add cbond type bond mode active-backup && ip link add d3 type dummy && ip link set d3 master cbond'
r sctp sh -c 'test -e /proc/net/sctp'
