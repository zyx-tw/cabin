<div align="center">

<h1>cabin</h1>

<p><strong>WebAssembly 裡的完整 Linux：在 Node 或瀏覽器跑 Docker、Kubernetes 與 systemd。</strong></p>

[![CI](https://img.shields.io/github/actions/workflow/status/zyx-tw/cabin/release.yml?branch=main&style=flat-square&label=CI)](https://github.com/zyx-tw/cabin/actions)
[![Release](https://img.shields.io/github/v/release/zyx-tw/cabin?style=flat-square&sort=semver)](https://github.com/zyx-tw/cabin/releases)
[![License](https://img.shields.io/badge/license-MIT%20%2B%20GPL--2.0-blue?style=flat-square)](LICENSE)

[English](README.md) | **繁體中文** | [简体中文](README.zh-CN.md)

</div>

```console
$ docker run -d -p 8080:80 nginx:alpine > /dev/null; curl -s -o /dev/null -w '%{http_code}\n' localhost:8080
200
```

cabin 是 [unkernel](https://github.com/pithings/unkernel)(編成 WebAssembly 的 Linux 7.3)的分支，補上 unkernel 為了體積而拿掉的核心功能。需要 guest 表現得像一台真正的伺服器時用它：有自己網路的容器、Kubernetes 節點、systemd 服務、LVM 或 NFS。

## 功能

- **像伺服器一樣跑 Docker**：bridge 網路、`-p`、容器 DNS、NAT，以及 `--cpus`、`-m` 資源限制。
- **跑 Kubernetes**：k3s 節點約 40 秒 Ready，Pod 有自己的 IP 與 Service；Talos 可在 Docker 裡跑(`talosctl cluster create docker`)。
- **用 systemd 開機**：執行 `cabin-systemd enable`，下次開機 PID 1 就是 systemd。
- **防火牆與路由**：iptables(legacy 與 nft)、nftables、conntrack、IPVS、ipset、IPv6、tc、WireGuard。
- **真正的儲存堆疊**：LVM、RAID、LUKS、XFS、btrfs、squashfs、FAT、exFAT、NFS v4、zram、io_uring。
- **多台 guest 互連**：`Switch` 把 guest 接到同一個乙太網路段，同一個 process 或跨主機都可以。

## 快速開始

```sh
npm install @zyx-tw/cabin
```

```js
import { createKernel, fetchDistro } from "@zyx-tw/cabin";

const vm = await createKernel({ distro: await fetchDistro("debian"), net: { kind: "net", backend: { kind: "direct" } } });
const r = await vm.exec("sh", ["-c", "iptables -t nat -L POSTROUTING && uname -r"]);
console.log(new TextDecoder().decode(r.stdout));
```

會印出 NAT 表與核心版本。SDK 與 unkernel 相同：磁碟、console、掛載主機目錄、快照、worker 與瀏覽器用法見 [docs/unkernel.md](docs/unkernel.md)。

## 用法

Debian 映像檔裡的 Docker：第一次用 `docker` 指令時會自動安裝並啟動。

```sh
docker network create app
docker run -d --name db --network app redis:alpine
docker run --rm --network app redis:alpine redis-cli -h db ping
```

systemd 當 PID 1(`cabin-systemd disable` 換回預設 init，核心參數加 `cabin.init=kw` 可跳過 systemd 一次)：

```sh
sudo cabin-systemd enable && sudo reboot
```

2 台 guest 接同一個網段，分別是 10.0.2.15 與 10.0.2.16，都能連外：

```js
import { Switch, createKernel, directBackend, fetchDistro } from "@zyx-tw/cabin";

const sw = new Switch({ backend: directBackend() });
const distro = await fetchDistro("debian");
const [a, b] = await Promise.all([createKernel({ distro, net: sw.port() }), createKernel({ distro, net: sw.port() })]);
```

guest 在不同 process、分頁或主機時：每個 `Switch` 給不同的位址範圍(`firstHost`)，再用 `sw.trunk(streamTrunk(socket))` 或 `sw.trunk(messageTrunk(webSocket))` 連起來。

## 在網頁 app 裡用(Vite、Next.js)

```js
import { createKernel } from "@zyx-tw/cabin";

const vm = await createKernel({ distro: "/distros/debian.erofs", cpus: 2, worker: true });
```

1. 把 release 的 `debian.erofs` 與 `distros.json` 放進靜態目錄(`public/distros/`)：瀏覽器不能跨來源抓 GitHub release 的檔案。
2. 送出 `Cross-Origin-Opener-Policy: same-origin` 與 `Cross-Origin-Embedder-Policy: require-corp`，否則 guest 只有 1 個 CPU。Vite 設在 `server.headers` 與 `preview.headers`，Next.js 設在 `next.config` 的 `headers()`。
3. Next.js 裡要在 client component 建立 kernel(`"use client"`，放在 `useEffect` 裡)。
4. 要用 apt 與 `docker pull`，傳入 `net: wispBackend("wss://...")`：一台你自己架的 [Wisp](https://github.com/MercuryWorkshop/wisp-protocol) 代理。

bundler 會把 `unkernel.wasm`(21 MiB)複製到靜態檔旁邊。桌機 Chromium 上熱開機約 1.2 秒，按鍵回應約 56 ms。

## 與 unkernel 比較

| | unkernel | cabin |
|---|---|---|
| Docker | 只有主機網路，`-p` 無效 | bridge 網路、`-p`、DNS、資源限制、cgroup namespace |
| Kubernetes | 無 | k3s(可用 `Switch` 跨多個節點)、Docker 裡的 Talos |
| Debian 映像檔的 systemd | 無 | `cabin-systemd enable` |
| netfilter | 無 | iptables、nftables、conntrack、NAT、IPVS |
| IPv6 | 無 | 有 |
| cgroup v2 控制器 | pids | cpu、cpuset、memory、io、pids、freezer |
| ext4 與 overlay 以外的儲存 | loop、FUSE、9p | LVM、RAID、LUKS、XFS、btrfs、NFS v4 等 |
| LSM | 無 | AppArmor、Landlock、Yama |
| 多台 guest 同一網路 | 無 | `Switch` 與 trunk |
| bundle 大小 | 11 MiB | 23 MiB |

完整選項清單在 [kernel/cabin.config](kernel/cabin.config)。

## 運作方式

```mermaid
flowchart LR
  U[上游 unkernel] -->|每日合併| C[cabin main]
  C --> K[核心：kw_defconfig + cabin.config]
  C --> D[Debian 映像檔：Docker shim、systemd unit]
  K --> B[unkernel.wasm]
  D --> E[debian.erofs]
```

cabin 是疊在 unkernel 上的薄層：一個額外的核心設定片段(`kernel/cabin.config`，由 `kernel/build.sh` 套用)、2 個核心 patch(`kernel/patches/linux/9*.patch`)、Debian 映像檔的 `docker` shim 與 init 修改，以及虛擬交換器 `js/cabin/`。上游每天合併一次，測試通過就自動發版。repo 裡沒有密鑰；npm 發佈用 trusted publishing。
