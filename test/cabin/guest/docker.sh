# SPDX-License-Identifier: MIT
# Copyright (C) 2026 zyx-tw/cabin contributors
# Docker with its own bridge network: published ports, container DNS, NAT
# and resource limits.
# debian-docker has Docker in the image, not started and not configured:
# the shim writes daemon.json at the first docker command, then the init
# script is enabled for the next boot.
if dpkg -s docker.io >/dev/null 2>&1; then
	preinstalled=1
	r image-idle sh -c '! pgrep -x dockerd >/dev/null && [ ! -e /etc/docker/daemon.json ] && ls /etc/rc2.d/K??docker >/dev/null'
	r version-no-daemon sh -c 'docker --version | grep -q "^Docker version" && ! pgrep -x dockerd >/dev/null && [ ! -e /etc/docker/daemon.json ]'
	r image-groups sh -c 'i=$(getent group input | cut -d: -f3); d=$(getent group docker | cut -d: -f3); [ -n "$i" ] && [ -n "$d" ] && [ "$i" != "$d" ]'
fi
first=$(docker info 2>&1) || echo "FAIL docker-install"
if [ -n "${preinstalled:-}" ]; then
	r image-quiet-start sh -c 'case $1 in *"already mounted"*) exit 1 ;; esac' sh "$first"
	r image-no-install sh -c 'case $1 in *"apt-get install"*) exit 1 ;; esac' sh "$first"
	r image-man sh -c 'man -w ls >/dev/null && man -w 7 signal >/dev/null && man -w apt-get >/dev/null && man -k mkdir | grep -q "^mkdir (1)"'
	r image-user-in-group sh -c 'id -nG user | tr " " "\n" | grep -qx docker'
	r image-user-runs-docker sudo -u user sh -c 'docker version >/dev/null'
	r image-configured sh -c 'grep -q kw-crun /etc/docker/daemon.json && ls /etc/rc2.d/S??docker >/dev/null && ! ls /etc/rc2.d/K??docker >/dev/null 2>&1'
fi
r bridge-network sh -c 'docker network inspect bridge >/dev/null && ip link show docker0 >/dev/null'
r publish sh -c 'docker run -d --name web -p 8080:80 nginx:alpine >/dev/null && for i in $(seq 120); do [ "$(curl -s -o /dev/null -w %{http_code} http://127.0.0.1:8080/)" = 200 ] && exit 0; sleep 1; done; exit 1'
r dns sh -c 'docker network create n >/dev/null && docker run -d --name peer --network n alpine sleep 600 >/dev/null && docker run --rm --network n alpine ping -c1 -W5 peer >/dev/null'
r egress sh -c 'docker run --rm alpine wget -q -O /dev/null http://deb.debian.org/'
r limits sh -c 'id=$(docker run -d --cpus 0.5 -m 64m alpine sleep 600) && d=$(find /sys/fs/cgroup -maxdepth 4 -type d -name "*$id*" | head -1) && test -n "$d" && grep -qx 67108864 $d/memory.max && grep -qx "50000 100000" $d/cpu.max'
r oom-kill sh -c 'docker run --rm -m 32m alpine sh -c "head -c 200m /dev/zero | tail" >/dev/null 2>&1; [ $? = 137 ]'
# dockerd gone (kill -9 leaves its socket file): the next command starts it
# again instead of trusting the stale socket.
r stale-socket sh -c 'pkill -9 dockerd; pkill -9 containerd; sleep 1; [ -S /run/docker.sock ] && ! pgrep -x dockerd >/dev/null && docker info >/dev/null'
