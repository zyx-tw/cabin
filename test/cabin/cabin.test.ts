// SPDX-License-Identifier: MIT
// Copyright (C) 2026 zyx-tw/cabin contributors
// cabin's checks: what a full Linux userland expects of the kernel and the
// Debian image, each suite in a fresh guest. A suite is a shell script in
// guest/ (with guest/lib.sh) that prints "PASS name" or "FAIL name: why"
// per check; the suite passes when nothing failed.
//
//   node --test test/cabin/cabin.test.ts
//   CABIN_BUILD=dir ...        # a KW_BUILD with bundle/ and distro/ (default vendor/build)
//   CABIN_ONLY=net,docker ...  # only these suites
//
// Suites: features (each kernel feature, no downloads; CI's default with
// switch), net, storage, security, docker (on debian, where Docker installs
// at its first use, and on debian-docker, which has it in the image), k3s
// and talos (2 CPUs, the SMP kernel),
// systemd (cabin-systemd enable, then a second boot from the same data
// disk), switch (2 guests on one Switch). They need network access (apt,
// Docker Hub, GitHub).

import assert from "node:assert/strict";
import { existsSync, mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { Switch, bundledBoot, createImageFromKwsparse, createKernel, directBackend, openDisk } from "../../js/node.ts";
import type { NetDevice } from "../../js/core/kernel.ts";

const root = new URL("../../", import.meta.url).pathname;
const build = process.env.CABIN_BUILD ?? join(root, "vendor/build");
const kernel = join(build, "bundle/unkernel.wasm");
const distro = join(build, "distro/debian.erofs");
const only = process.env.CABIN_ONLY?.split(",").filter(Boolean);
const missing = [kernel, distro].find((f) => !existsSync(f));
const distroFile = (name = "debian"): string => join(build, "distro", `${name}.erofs`);
const skip = (name: string, image?: string): string | false =>
	missing ? `${missing} is not built (kernel/build.sh smp, kernel/build.sh distro debian)`
		: image && !existsSync(image) ? `${image} is not built (KW_DEBIAN_DOCKER=1 kernel/build.sh distro debian)`
		: only && !only.includes(name) ? "not in CABIN_ONLY" : false;

const guest = (f: string): string => readFileSync(new URL(`./guest/${f}`, import.meta.url), "utf8");
const dec = (x: string | Uint8Array): string => (typeof x === "string" ? x : new TextDecoder().decode(x));

type Guest = Awaited<ReturnType<typeof createKernel>>;

interface BootOptions {
	cpus?: number;
	memoryMiB?: number;
	net?: NetDevice;
	disk?: string;
	distro?: string; // an image of distro/ other than debian
}

async function boot(o: BootOptions = {}): Promise<Guest> {
	return createKernel({
		kernel,
		distro: o.distro ? distroFile(o.distro) : distro,
		net: o.net ?? directBackend(),
		memoryMiB: o.memoryMiB ?? 2048,
		...(o.cpus ? { cpus: o.cpus } : {}),
		...(o.disk ? { disks: [await openDisk(o.disk)] } : {}),
	});
}

/**
 * Run a script as root; resolves with its output. The output also goes to
 * /tmp/cabin-check.out in the guest, so a script that times out still shows
 * how far it got.
 */
async function sh(vm: Guest, script: string, timeoutS: number): Promise<string> {
	const b64 = Buffer.from(script).toString("base64");
	let timer: ReturnType<typeof setTimeout> | undefined;
	const late = new Promise<"late">((res) => {
		timer = setTimeout(() => res("late"), timeoutS * 1000);
	});
	try {
		const cmd = `echo ${b64} | base64 -d > /tmp/cabin-check.sh && sh /tmp/cabin-check.sh > /tmp/cabin-check.out 2>&1; cat /tmp/cabin-check.out`;
		const r = await Promise.race([vm.exec("sh", ["-c", cmd], { user: "root" }), late]);
		if (r !== "late") return dec(r.stdout) + dec(r.stderr);
		const soFar = await vm.exec("cat", ["/tmp/cabin-check.out"], { user: "root" }).then((x) => dec(x.stdout), () => "");
		throw new Error(`timed out after ${timeoutS} s; the output so far:\n${soFar.slice(-3000)}`);
	} finally {
		clearTimeout(timer);
	}
}

async function shutdown(vm: Guest): Promise<void> {
	await vm.exec("poweroff", [], { user: "root" }).catch(() => {});
	await Promise.race([vm.exited, new Promise((res) => setTimeout(res, 30_000))]);
	await vm.stop().catch(() => {});
}

/** Check a suite's output: at least one PASS, no FAIL. */
function verdict(out: string, log: (s: string) => void): void {
	const lines = out.split("\n").filter((l) => /^(PASS|FAIL) /.test(l));
	for (const l of lines) log(l);
	const failed = lines.filter((l) => l.startsWith("FAIL "));
	assert.ok(lines.length > 0, `no checks ran:\n${out.slice(-2000)}`);
	assert.deepEqual(failed, [], `${failed.length} of ${lines.length} checks failed`);
}

/** A suite on debian, and again on each image of `also` (a test "NAME (IMAGE)", in CABIN_ONLY as NAME). */
function suite(name: string, opts: BootOptions & { timeoutS: number; also?: string[] }): void {
	for (const image of [undefined, ...(opts.also ?? [])]) {
		test(image ? `${name} (${image})` : name, { skip: skip(name, image && distroFile(image)), timeout: (opts.timeoutS + 120) * 1000 }, async (t) => {
			const vm = await boot({ ...opts, distro: image });
			try {
				verdict(await sh(vm, guest("lib.sh") + guest(`${name}.sh`), opts.timeoutS), (s) => t.diagnostic(s));
			} finally {
				await shutdown(vm);
			}
		});
	}
}

// The fast suite: what CI runs on every pull request (with switch).
suite("features", { cpus: 2, timeoutS: 300 });
suite("net", { timeoutS: 900 });
// One CPU: io_uring can hang on SMP (about 1 run in 10; README, Limits).
suite("storage", { timeoutS: 1500 });
suite("security", { timeoutS: 900 });
// On debian-docker the same checks follow what its image promises first.
suite("docker", { cpus: 2, memoryMiB: 3072, timeoutS: 1800, also: ["debian-docker"] });
suite("k3s", { cpus: 2, memoryMiB: 3072, timeoutS: 1800 });
// Talos asks for 2 GiB for its node, on top of Docker.
suite("talos", { cpus: 2, memoryMiB: 4000, timeoutS: 2400 });

test("systemd", { skip: skip("systemd"), timeout: 1800_000 }, async (t) => {
	const dir = mkdtempSync(join(tmpdir(), "cabin-systemd-"));
	// A data disk from the kernel's template: the root overlay's changes persist on it.
	const disk = join(dir, "data.img");
	const tpl = join(build, "disk/kwdata.kwsparse.gz");
	await createImageFromKwsparse(disk, existsSync(tpl) ? readFileSync(tpl) : bundledBoot(await WebAssembly.compile(readFileSync(kernel))).datadisk!);
	try {
		const first = await boot({ disk });
		try {
			const out = await sh(first, guest("lib.sh") + "r enable cabin-systemd enable\n", 1200);
			verdict(out, (s) => t.diagnostic(s));
		} finally {
			await shutdown(first);
		}
		const second = await boot({ disk });
		try {
			const out = await sh(
				second,
				guest("lib.sh") +
					`r pid1 sh -c 'test "$(cat /proc/1/comm)" = systemd'
r running sh -c 'for i in $(seq 60); do s=$(systemctl is-system-running); [ "$s" = running ] && exit 0; sleep 1; done; echo "$s"; systemctl --failed --no-legend; exit 1'
r units sh -c 'systemctl is-active cabin-net cabin-kwtty cabin-console'
r service sh -c 'systemd-run --unit cabin-t --wait true'
r disable cabin-systemd disable
`,
				600,
			);
			verdict(out, (s) => t.diagnostic(s));
		} finally {
			await shutdown(second);
		}
	} finally {
		rmSync(dir, { recursive: true, force: true });
	}
});

test("switch", { skip: skip("switch"), timeout: 1200_000 }, async (t) => {
	const sw = new Switch({ backend: directBackend() });
	const [a, b] = await Promise.all([boot({ net: sw.port(), memoryMiB: 1024 }), boot({ net: sw.port(), memoryMiB: 1024 })]);
	try {
		const prep = guest("lib.sh") + "need iputils-ping netcat-openbsd\n";
		await Promise.all([sh(a, prep, 600), sh(b, prep, 600)]);
		const addr = async (vm: Guest) => (await sh(vm, "ip -4 -o addr show eth0 | awk '{print $4}'", 30)).trim();
		assert.deepEqual([await addr(a), await addr(b)], ["10.0.2.15/24", "10.0.2.16/24"]);
		verdict(await sh(a, guest("lib.sh") + "r ping-b sh -c 'ping -c3 -W2 10.0.2.16 >/dev/null'\nr egress sh -c 'curl -sf -o /dev/null http://deb.debian.org/'\n", 120), (s) => t.diagnostic(`a: ${s}`));
		verdict(await sh(b, guest("lib.sh") + "r ping-a sh -c 'ping -c3 -W2 10.0.2.15 >/dev/null'\n", 120), (s) => t.diagnostic(`b: ${s}`));
		await sh(b, "(nc -l 9000 > /tmp/got &); sleep 1", 30);
		await sh(a, "echo cabin-switch | nc -N 10.0.2.16 9000", 30);
		assert.equal((await sh(b, "sleep 1; cat /tmp/got", 30)).trim(), "cabin-switch");
	} finally {
		await Promise.all([shutdown(a), shutdown(b)]);
	}
});
