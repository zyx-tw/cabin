<div align="center">

<h1>cabin</h1>

<p><strong>WebAssembly 里的完整 Linux：在 Node 或浏览器跑 Docker、Kubernetes 与 systemd。</strong></p>

[![CI](https://img.shields.io/github/actions/workflow/status/zyx-tw/cabin/release.yml?branch=main&style=flat-square&label=CI)](https://github.com/zyx-tw/cabin/actions)
[![Release](https://img.shields.io/github/v/release/zyx-tw/cabin?style=flat-square&sort=semver)](https://github.com/zyx-tw/cabin/releases)
[![License](https://img.shields.io/badge/license-MIT%20%2B%20GPL--2.0-blue?style=flat-square)](LICENSE)

[English](README.md) | [繁體中文](README.zh-TW.md) | **简体中文**

</div>

```console
$ docker run -d -p 8080:80 nginx:alpine > /dev/null; curl -s -o /dev/null -w '%{http_code}\n' localhost:8080
200
```

cabin 是 [unkernel](https://github.com/pithings/unkernel)(编成 WebAssembly 的 Linux 7.3)的分支，补上 unkernel 为了体积而拿掉的内核功能。需要 guest 表现得像一台真正的服务器时用它：有自己网络的容器、Kubernetes 节点、systemd 服务、LVM 或 NFS。

## 功能

- **像服务器一样跑 Docker**：bridge 网络、`-p`、容器 DNS、NAT，以及 `--cpus`、`-m` 资源限制。
- **跑 Kubernetes**：k3s 节点约 40 秒 Ready，Pod 有自己的 IP 与 Service；Talos 可在 Docker 里跑(`talosctl cluster create docker`)。
- **用 systemd 开机**：运行 `cabin-systemd enable`，下次开机 PID 1 就是 systemd。
- **防火墙与路由**：iptables(legacy 与 nft)、nftables、conntrack、IPVS、ipset、IPv6、tc、WireGuard。
- **真正的保存堆栈**：LVM、RAID、LUKS、XFS、btrfs、squashfs、FAT、exFAT、NFS v4、zram、io_uring。
- **多台 guest 互连**：`Switch` 把 guest 接到同一个以太网路段，同一个 process 或跨主机都可以。

## 快速开始

```sh
npm install @zyx-tw/cabin
```

```js
import { createKernel, fetchDistro } from "@zyx-tw/cabin";

const vm = await createKernel({ distro: await fetchDistro("debian"), net: { kind: "net", backend: { kind: "direct" } } });
const r = await vm.exec("sh", ["-c", "iptables -t nat -L POSTROUTING && uname -r"]);
console.log(new TextDecoder().decode(r.stdout));
```

会印出 NAT 表与内核版本。SDK 与 unkernel 相同：磁盘、console、挂载主机目录、快照、worker 与浏览器用法见 [docs/unkernel.md](docs/unkernel.md)。

## 用法

Debian 映像档里的 Docker：第一次用 `docker` 指令时会自动安装并启动。

```sh
docker network create app
docker run -d --name db --network app redis:alpine
docker run --rm --network app redis:alpine redis-cli -h db ping
```

systemd 当 PID 1(`cabin-systemd disable` 换回缺省 init，内核参数加 `cabin.init=kw` 可跳过 systemd 一次)：

```sh
sudo cabin-systemd enable && sudo reboot
```

2 台 guest 接同一个网段，分别是 10.0.2.15 与 10.0.2.16，都能连外：

```js
import { Switch, createKernel, directBackend, fetchDistro } from "@zyx-tw/cabin";

const sw = new Switch({ backend: directBackend() });
const distro = await fetchDistro("debian");
const [a, b] = await Promise.all([createKernel({ distro, net: sw.port() }), createKernel({ distro, net: sw.port() })]);
```

guest 在不同 process、分页或主机时：每个 `Switch` 给不同的地址范围(`firstHost`)，再用 `sw.trunk(streamTrunk(socket))` 或 `sw.trunk(messageTrunk(webSocket))` 连起来。

## 在网页 app 里用(Vite、Next.js)

```js
import { createKernel } from "@zyx-tw/cabin";

const vm = await createKernel({ distro: "/distros/debian.erofs", cpus: 2, worker: true });
```

1. 把 release 的 `debian.erofs` 与 `distros.json` 放进静态目录(`public/distros/`)：浏览器不能跨来源抓 GitHub release 的文件。
2. 发送 `Cross-Origin-Opener-Policy: same-origin` 与 `Cross-Origin-Embedder-Policy: require-corp`，否则 guest 只有 1 个 CPU。Vite 设在 `server.headers` 与 `preview.headers`，Next.js 设在 `next.config` 的 `headers()`。
3. Next.js 里要在 client component 创建 kernel(`"use client"`，放在 `useEffect` 里)。
4. 要用 apt 与 `docker pull`，传入 `net: wispBackend("wss://...")`：一台你自己架的 [Wisp](https://github.com/MercuryWorkshop/wisp-protocol) 代理。

bundler 会把 `unkernel.wasm`(21 MiB)复制到静态文件旁边。桌面 Chromium 上热启动约 1.2 秒，按键响应约 56 ms。

## 与 unkernel 比较

| | unkernel | cabin |
|---|---|---|
| Docker | 只有主机网络，`-p` 无效 | bridge 网络、`-p`、DNS、资源限制、cgroup namespace |
| Kubernetes | 无 | k3s(可用 `Switch` 跨多个节点)、Docker 里的 Talos |
| Debian 映像档的 systemd | 无 | `cabin-systemd enable` |
| netfilter | 无 | iptables、nftables、conntrack、NAT、IPVS |
| IPv6 | 无 | 有 |
| cgroup v2 控制器 | pids | cpu、cpuset、memory、io、pids、freezer |
| ext4 与 overlay 以外的保存 | loop、FUSE、9p | LVM、RAID、LUKS、XFS、btrfs、NFS v4 等 |
| LSM | 无 | AppArmor、Landlock、Yama |
| 多台 guest 同一网络 | 无 | `Switch` 与 trunk |
| bundle 大小 | 11 MiB | 23 MiB |

完整选项清单在 [kernel/cabin.config](kernel/cabin.config)。

## 运作方式

```mermaid
flowchart LR
  U[上游 unkernel] -->|每日合并| C[cabin main]
  C --> K[内核：kw_defconfig + cabin.config]
  C --> D[Debian 映像档：Docker shim、systemd unit]
  K --> B[unkernel.wasm]
  D --> E[debian.erofs]
```

cabin 是叠在 unkernel 上的薄层：一个额外的内核设置片段(`kernel/cabin.config`，由 `kernel/build.sh` 套用)、2 个内核 patch(`kernel/patches/linux/9*.patch`)、Debian 映像档的 `docker` shim 与 init 修改，以及虚拟交换器 `js/cabin/`。上游每天合并一次，测试通过就自动发版。repo 里没有密钥；npm 发布用 trusted publishing。
