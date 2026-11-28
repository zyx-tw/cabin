# SPDX-License-Identifier: MIT
# Copyright (C) 2026 zyx-tw/cabin contributors
# Sourced by every cabin guest check: r NAME CMD... runs CMD and prints
# "PASS NAME" or "FAIL NAME: <the last lines of its output>"; a check that
# runs longer than CHECK_TIMEOUT seconds (default 300) fails.
export DEBIAN_FRONTEND=noninteractive PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
r() {
	n=$1
	shift
	if out=$(timeout -k 10 "${CHECK_TIMEOUT:-300}" "$@" 2>&1); then echo "PASS $n"; else echo "FAIL $n: $(echo "$out" | tail -3 | tr '\n' ' ')"; fi
}
need() {
	apt-get update -qq >/dev/null 2>&1
	apt-get install -y -qq "$@" >/dev/null 2>&1 || echo "FAIL apt: $*"
}
