// SPDX-License-Identifier: MIT
// Copyright (C) 2026 zyx-tw/cabin contributors
// A virtual Ethernet switch that joins several guests on one L2 segment
// (10.0.2.0/24). Each port keeps its own NetStack as the uplink: frames to
// the gateway go to that stack (NAT to the host network), frames to another
// guest go straight to that guest's port. Guests get 10.0.2.15, .16, ... by
// DHCP, in the order ports are created.
//
//   const sw = new Switch({ backend: directBackend() });
//   const a = await createKernel({ ..., net: sw.port() });
//   const b = await createKernel({ ..., net: sw.port() });
//
// A trunk carries frames to another switch (another process, tab or host):
// sw.trunk({ send, onFrame }) with any message transport (WebSocket,
// BroadcastChannel, MessagePort).
import type { Kernel, NetDevice } from "../core/kernel.ts";
import { NetStack, ip4, type NetBackend } from "../core/net.ts";

const BROADCAST = 1;
/** Host parts below this (gateway .2, DNS .3) belong to the uplink; guests start here. */
export const FIRST_GUEST = 15;
const macKey = (f: Uint8Array, at: number): string => Array.from(f.subarray(at, at + 6), (b) => b.toString(16).padStart(2, "0")).join(":");

export interface SwitchOptions {
	/** Uplink backend shared by every port's NetStack. Default: none (an isolated segment). */
	backend?: NetBackend;
	/** First guest host part; later ports count up. Default 15 (10.0.2.15). Give each switch joined by a trunk its own range. */
	firstHost?: number;
	log?: (msg: string) => void;
}

export interface Trunk {
	send(frame: Uint8Array): void;
	/** The switch sets this; call it with each frame that arrives from the far side. */
	onFrame?: (frame: Uint8Array) => void;
}

interface Sink {
	deliver(frame: Uint8Array): void;
}

export class Switch {
	readonly opts: SwitchOptions;
	readonly ports: SwitchPort[] = [];
	readonly trunks: Sink[] = [];
	/** MAC -> where it was last seen. */
	readonly table = new Map<string, Sink>();

	constructor(opts: SwitchOptions = {}) {
		this.opts = opts;
	}

	/** A NetDevice for one more guest. */
	port(): SwitchPort {
		const i = this.ports.length;
		const host = Math.max(FIRST_GUEST, this.opts.firstHost ?? FIRST_GUEST) + i;
		const p = new SwitchPort(this, i, host);
		this.ports.push(p);
		return p;
	}

	/** Join another switch through a message transport. */
	trunk(t: Trunk): void {
		const sink: Sink = { deliver: (f) => t.send(f) };
		this.trunks.push(sink);
		t.onFrame = (f) => this.forward(sink, f);
	}

	/** A frame entering the segment from `from`. */
	forward(from: Sink, f: Uint8Array): void {
		if (f.length < 14) return;
		this.table.set(macKey(f, 6), from);
		if (f[0]! & BROADCAST) {
			for (const p of this.ports) if (p !== from) p.deliver(f);
			if (!this.trunks.includes(from as never)) for (const t of this.trunks) t.deliver(f);
			return;
		}
		const to = this.table.get(macKey(f, 0));
		if (to && to !== from) return to.deliver(f);
		if (to) return;
		for (const p of this.ports) if (p !== from) p.deliver(f);
		if (!this.trunks.includes(from as never)) for (const t of this.trunks) t.deliver(f);
	}
}

export class SwitchPort implements NetDevice {
	readonly sw: Switch;
	readonly index: number;
	readonly ip: number;
	readonly mac: Uint8Array;
	readonly stack: NetStack | null;
	out: (frame: Uint8Array) => void = () => {};

	constructor(sw: Switch, index: number, host: number) {
		this.sw = sw;
		this.index = index;
		this.ip = ip4(`10.0.2.${host}`);
		// From the address, so guests behind different switches never share a MAC.
		const mac = `52:54:0a:00:02:${host.toString(16).padStart(2, "0")}`;
		this.stack = sw.opts.backend ? new NetStack({ backend: sw.opts.backend, mac, log: sw.opts.log }) : null;
		if (this.stack) this.stack.guest = this.ip;
		this.mac = this.stack?.mac ?? Uint8Array.from(mac.split(":").map((h) => parseInt(h, 16)));
	}

	attach(kernel: Kernel): void {
		this.out = (f) => kernel.receiveFrame(f);
		if (this.stack) this.stack.output = this.out;
	}

	/** A frame for this guest, from the segment. */
	deliver(f: Uint8Array): void {
		this.out(f);
	}

	/** A frame from this guest. */
	send(f: Uint8Array): void {
		const s = this.stack;
		const toGw = s && macKey(f, 0) === macKey(s.gwMac, 0);
		if (toGw) return s.send(f);
		if (f[0]! & BROADCAST) {
			// ARP for a guest address (host part 15 and up, here or behind a
			// trunk): that guest answers, not the uplink.
			const arp = f.length >= 42 && f[12] === 0x08 && f[13] === 0x06;
			if (s && !(arp && f[41]! >= FIRST_GUEST)) s.send(f);
		}
		this.sw.forward(this, f);
	}

	close(): void {
		this.stack?.close();
	}
}
