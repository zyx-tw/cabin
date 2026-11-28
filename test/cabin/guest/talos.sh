# SPDX-License-Identifier: MIT
# Copyright (C) 2026 zyx-tw/cabin contributors
# talos: a Talos Linux control plane in Docker (talosctl cluster create
# docker), the cluster its own Kubernetes runs. Needs cgroup namespaces:
# Talos makes its cgroups inside its container.
CHECK_TIMEOUT=900
r docker sh -c 'docker info >/dev/null'
r cgroupns sh -c '! grep -q default-cgroupns-mode /etc/docker/daemon.json'
r download sh -c 'v=v1.14.7 a=$(dpkg --print-architecture) && curl -sfL -o /usr/local/bin/talosctl https://github.com/siderolabs/talos/releases/download/$v/talosctl-linux-$a && curl -sfL -o /usr/local/bin/kubectl https://dl.k8s.io/release/v1.37.1/bin/linux/$a/kubectl && chmod +x /usr/local/bin/talosctl /usr/local/bin/kubectl'
r create sh -c 'talosctl cluster create docker --workers 0 --memory-controlplanes 2048MiB --cpus-controlplanes 2 > /tmp/talos-create.log 2>&1 || { tail -3 /tmp/talos-create.log; exit 1; }'
r node-ready sh -c 'talosctl kubeconfig /tmp/talos-kc -n 10.5.0.2 -e 10.5.0.2 --force >/dev/null && KUBECONFIG=/tmp/talos-kc kubectl wait --for=condition=Ready node --all --timeout=300s'
r system-pods sh -c 'KUBECONFIG=/tmp/talos-kc kubectl wait -n kube-system --for=condition=Ready pod --all --timeout=300s'
talosctl cluster destroy >/dev/null 2>&1
