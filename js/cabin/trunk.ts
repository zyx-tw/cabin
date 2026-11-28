// SPDX-License-Identifier: MIT
// Copyright (C) 2026 zyx-tw/cabin contributors
// Trunk transports for Switch.trunk(): carry Ethernet frames between
// switches in different processes, tabs or hosts.
import type { Trunk } from "./switch.ts";

/** A byte stream (a Node net.Socket, a Duplex): each frame is a 2-byte length then the frame. */
export function streamTrunk(stream: { write(b: Uint8Array): unknown; on(ev: "data", fn: (b: Uint8Array) => void): unknown }): Trunk {
	const t: Trunk = {
		send(f) {
			const b = new Uint8Array(2 + f.length);
			b[0] = f.length >> 8;
			b[1] = f.length & 255;
			b.set(f, 2);
			stream.write(b);
		},
	};
	let buf = new Uint8Array(0);
	stream.on("data", (chunk) => {
		const next = new Uint8Array(buf.length + chunk.length);
		next.set(buf);
		next.set(chunk, buf.length);
		buf = next;
		while (buf.length >= 2) {
			const n = (buf[0]! << 8) | buf[1]!;
			if (buf.length < 2 + n) break;
			t.onFrame?.(buf.slice(2, 2 + n));
			buf = buf.subarray(2 + n);
		}
	});
	return t;
}

/** A WebSocket or BroadcastChannel-like port: one binary message per frame. */
export function messageTrunk(port: { send?(b: Uint8Array): void; postMessage?(b: Uint8Array): void; addEventListener(ev: "message", fn: (e: { data: unknown }) => void): void }): Trunk {
	if ("binaryType" in port) (port as { binaryType: string }).binaryType = "arraybuffer";
	const t: Trunk = {
		send(f) {
			if (port.send) port.send(f);
			else port.postMessage?.(f);
		},
	};
	port.addEventListener("message", (e) => {
		const d = e.data;
		if (d instanceof ArrayBuffer) t.onFrame?.(new Uint8Array(d));
		else if (d instanceof Uint8Array) t.onFrame?.(d);
	});
	return t;
}
