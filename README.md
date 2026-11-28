<div align="center">

<h1>cabin</h1>

<p><strong>Full Linux in WebAssembly: Docker, Kubernetes and systemd in Node or the browser.</strong></p>

[![CI](https://img.shields.io/github/actions/workflow/status/zyx-tw/cabin/release.yml?branch=main&style=flat-square&label=CI)](https://github.com/zyx-tw/cabin/actions)
[![Release](https://img.shields.io/github/v/release/zyx-tw/cabin?style=flat-square&sort=semver)](https://github.com/zyx-tw/cabin/releases)
[![License](https://img.shields.io/badge/license-MIT%20%2B%20GPL--2.0-blue?style=flat-square)](LICENSE)

**English** | [繁體中文](README.zh-TW.md) | [简体中文](README.zh-CN.md)

</div>

```console
$ docker run -d -p 8080:80 nginx:alpine > /dev/null; curl -s -o /dev/null -w '%{http_code}\n' localhost:8080
200
$ kubectl get nodes   # 2 guests on one Switch
NAME                 STATUS   ROLES           AGE   VERSION
unkernel-10-0-2-15   Ready    control-plane   26s   v1.37.2+k3s1
unkernel-10-0-2-16   Ready    <none>          3s    v1.37.2+k3s1
```

cabin is a fork of [unkernel](https://github.com/pithings/unkernel) (Linux 7.3 compiled to WebAssembly) with the parts of the kernel that unkernel leaves out to stay small. Use it when a guest has to behave like a real server: containers with their own networks, a Kubernetes node, systemd services, LVM or NFS.

## Features

- **Run Docker as on a server**: the bridge network, `-p`, container DNS, NAT and `--cpus` / `-m` limits.
- **Run Kubernetes**: a k3s node is Ready in about 40 s, and Pods get their own IPs and Services. Talos runs in Docker (`talosctl cluster create docker`).
- **Boot systemd**: `cabin-systemd enable`, and systemd is PID 1 from the next boot.
- **Firewall and route**: iptables (legacy and nft), nftables, conntrack, IPVS, ipset, IPv6, tc and WireGuard.
- **Use real storage stacks**: LVM, RAID, LUKS, XFS, btrfs, squashfs, FAT, exFAT, NFS v4, zram and io_uring.
- **Connect several guests**: `Switch` puts guests on one Ethernet segment, in one process or across hosts.

## Quick start

```sh
npm install @zyx-tw/cabin
```

```js
import { createKernel, fetchDistro } from "@zyx-tw/cabin";

const vm = await createKernel({ distro: await fetchDistro("debian"), net: { kind: "net", backend: { kind: "direct" } } });
const r = await vm.exec("sh", ["-c", "iptables -t nat -L POSTROUTING && uname -r"]);
console.log(new TextDecoder().decode(r.stdout));
```

It prints the NAT table and the kernel version. The SDK is the same as unkernel's: [docs/unkernel.md](docs/unkernel.md) covers disks, the console, host mounts, snapshots, workers and the browser.

## Usage

Docker in the Debian image: the `docker` command installs and starts Docker on first use.

```sh
docker network create app
docker run -d --name db --network app redis:alpine
docker run --rm --network app redis:alpine redis-cli -h db ping
```

systemd as PID 1 (`cabin-systemd disable` goes back to the default init, `cabin.init=kw` on the kernel command line skips systemd once):

```sh
sudo cabin-systemd enable && sudo reboot
```

Two guests on one segment, 10.0.2.15 and 10.0.2.16, both with internet access:

```js
import { Switch, createKernel, directBackend, fetchDistro } from "@zyx-tw/cabin";

const sw = new Switch({ backend: directBackend() });
const distro = await fetchDistro("debian");
const [a, b] = await Promise.all([createKernel({ distro, net: sw.port() }), createKernel({ distro, net: sw.port() })]);
```

Guests in different processes, tabs or hosts: give each `Switch` its own address range (`firstHost`) and join them with `sw.trunk(streamTrunk(socket))` or `sw.trunk(messageTrunk(webSocket))`.

## In a web app (Vite, Next.js)

```js
import { createKernel } from "@zyx-tw/cabin";

const vm = await createKernel({ distro: "/distros/debian.erofs", cpus: 2, worker: true });
```

1. Put `debian.erofs` and `distros.json` from a release in your static folder (`public/distros/`): browsers cannot fetch GitHub release files from another origin.
2. Send `Cross-Origin-Opener-Policy: same-origin` and `Cross-Origin-Embedder-Policy: require-corp`, or the guest gets 1 CPU. Vite: `server.headers` and `preview.headers`. Next.js: `headers()` in `next.config`.
3. In Next.js, create the kernel in a client component (`"use client"`, inside `useEffect`).
4. For apt and `docker pull`, pass `net: wispBackend("wss://...")`: a [Wisp](https://github.com/MercuryWorkshop/wisp-protocol) proxy you host.

The bundler copies `unkernel.wasm` (21 MiB) next to your assets. On a desktop Chromium a warm boot takes about 1.2 s, and a key echoes in about 56 ms.

## Compared with unkernel

| | unkernel | cabin |
|---|---|---|
| Docker | host network only, `-p` ignored | bridge network, `-p`, DNS, limits, cgroup namespaces |
| Kubernetes | no | k3s (several nodes over `Switch`), Talos in Docker |
| systemd in the Debian image | no | `cabin-systemd enable` |
| netfilter | none | iptables, nftables, conntrack, NAT, IPVS |
| IPv6 | no | yes |
| cgroup v2 controllers | pids | cpu, cpuset, memory, io, pids, freezer |
| storage beyond ext4 and overlay | loop, FUSE, 9p | LVM, RAID, LUKS, XFS, btrfs, NFS v4 and more |
| LSMs | none | AppArmor, Landlock, Yama |
| several guests on one network | no | `Switch` and trunks |
| bundle size | 11 MiB | 23 MiB |

The full option list is [kernel/cabin.config](kernel/cabin.config).

## How it works

```mermaid
flowchart LR
  U[upstream unkernel] -->|daily merge| C[cabin main]
  C --> K[kernel: kw_defconfig + cabin.config]
  C --> D[Debian image: Docker shim, systemd units]
  K --> B[unkernel.wasm]
  D --> E[debian.erofs]
```

cabin is a thin layer on unkernel: an extra kernel config fragment (`kernel/cabin.config`, applied by `kernel/build.sh`), 2 kernel patches (`kernel/patches/linux/9*.patch`), changes to the Debian image's `docker` shim and init, and `js/cabin/` for the virtual switch. Every upstream commit is merged daily, and a release is cut when the merge passes the tests. No secrets live in the repo; npm publishing uses trusted publishing.

## For AI agents

Facts for coding agents and LLM tools. The rules for changing the code are in [AGENTS.md](AGENTS.md).

- **Summary**: A fork of unkernel (Linux on WebAssembly) with netfilter, bridge, full cgroup v2, storage stacks, LSMs, systemd and a virtual switch.
- **Type**: library
- **Interfaces**: npm package `@zyx-tw/cabin` (`createKernel`, `Switch`), CLI `node js/cli.ts`
- **Install**: `npm install @zyx-tw/cabin`
- **Run**: `node js/cli.ts --distro vendor/build/distro/debian.erofs`
- **Verify**: `pnpm test:cabin`
- **Config**: `KW_CABIN=0` (build upstream's kernel options only), `CABIN_BUILD`, `CABIN_ONLY` (tests)
- **Secrets**: none
- **Limits**: on 2 or more CPUs an io_uring program can hang (about 1 run in 10, not killable); no syscall auditing (no audit file watches); no perf events; a snapshot can fail with EBUSY while a network namespace is being removed; guests reach the internet over TCP and UDP through the host, so inbound connections from outside need the SDK's port forwarding.

## Development

```sh
git clone https://github.com/zyx-tw/cabin && cd cabin
./setup.sh && pnpm install
kernel/build.sh all && pnpm test:cabin
```

CI builds the toolchain, both kernels and the images from source, then runs kwtest, the upstream tests and the fast cabin suites (`features`, one check per kernel feature, and `switch`). The daily upstream sync runs every suite. To run others on a branch:

```sh
gh workflow run release.yml --ref my-branch -f release=false -f suites=docker,k3s
```

## License

The SDK and tools are [MIT](LICENSE-MIT), the kernel and the guest images are [GPL-2.0](LICENSE). cabin builds on [unkernel](https://github.com/pithings/unkernel) by Pooya Parsa; [docs/unkernel.md](docs/unkernel.md) keeps its full README and credits.
