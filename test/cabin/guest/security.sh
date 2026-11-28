# SPDX-License-Identifier: MIT
# Copyright (C) 2026 zyx-tw/cabin contributors
# Security and accounting: LSMs, audit, PSI, the IO controller, namespaces.
need apparmor apparmor-utils auditd util-linux
mountpoint -q /sys/kernel/security || mount -t securityfs securityfs /sys/kernel/security
r lsm sh -c 'grep -q apparmor /sys/kernel/security/lsm && grep -q landlock /sys/kernel/security/lsm && grep -q yama /sys/kernel/security/lsm'
r apparmor sh -c 'aa-enabled >/dev/null && cp /bin/cat /tmp/t && printf "abi <abi/4.0>,\nprofile t /tmp/t {\n  /tmp/t mr,\n  /usr/lib/** mr,\n  /etc/ld.so.cache r,\n  deny /etc/passwd r,\n}\n" > /tmp/t.prof && apparmor_parser -r /tmp/t.prof && ! /tmp/t /etc/passwd >/dev/null 2>&1 && /tmp/t /etc/ld.so.cache >/dev/null'
# No syscall auditing (CONFIG_AUDITSYSCALL needs arch support): no file
# watches or syscall rules; the audit netlink, status and user messages work.
r audit sh -c 'auditctl -e 1 >/dev/null && auditctl -s | grep -q "enabled 1" && auditctl -m cabin-test'
r psi sh -c 'grep -q avg10 /proc/pressure/cpu && grep -q avg10 /proc/pressure/memory && grep -q avg10 /proc/pressure/io'
r io-cgroup sh -c 'grep -qw io /sys/fs/cgroup/cgroup.controllers && echo +io > /sys/fs/cgroup/cgroup.subtree_control && mkdir -p /sys/fs/cgroup/t && test -e /sys/fs/cgroup/t/io.max && rmdir /sys/fs/cgroup/t'
r namespaces sh -c 'unshare --user --map-root-user --mount --uts --ipc --pid --net --cgroup --time --fork sh -c "hostname x && hostname" | grep -qx x'
r checkpoint sh -c 'ls /proc/self/map_files >/dev/null && test -e /proc/sys/kernel/ns_last_pid'
r sysrq sh -c 'test -e /proc/sysrq-trigger'
r ptrace-scope sh -c 'test -e /proc/sys/kernel/yama/ptrace_scope'
