# SPDX-License-Identifier: MIT
# Copyright (C) 2026 zyx-tw/cabin contributors
# Docker with its own bridge network: published ports, container DNS, NAT
# and resource limits.
docker info >/dev/null 2>&1 || echo "FAIL docker-install"
r bridge-network sh -c 'docker network inspect bridge >/dev/null && ip link show docker0 >/dev/null'
r publish sh -c 'docker run -d --name web -p 8080:80 nginx:alpine >/dev/null && for i in $(seq 120); do [ "$(curl -s -o /dev/null -w %{http_code} http://127.0.0.1:8080/)" = 200 ] && exit 0; sleep 1; done; exit 1'
r dns sh -c 'docker network create n >/dev/null && docker run -d --name peer --network n alpine sleep 600 >/dev/null && docker run --rm --network n alpine ping -c1 -W5 peer >/dev/null'
r egress sh -c 'docker run --rm alpine wget -q -O /dev/null http://deb.debian.org/'
r limits sh -c 'id=$(docker run -d --cpus 0.5 -m 64m alpine sleep 600) && d=$(find /sys/fs/cgroup -maxdepth 4 -type d -name "*$id*" | head -1) && test -n "$d" && grep -qx 67108864 $d/memory.max && grep -qx "50000 100000" $d/cpu.max'
r oom-kill sh -c 'docker run --rm -m 32m alpine sh -c "head -c 200m /dev/zero | tail" >/dev/null 2>&1; [ $? = 137 ]'
