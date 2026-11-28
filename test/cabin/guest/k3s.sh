# SPDX-License-Identifier: MIT
# Copyright (C) 2026 zyx-tw/cabin contributors
# k3s: a single-node Kubernetes cluster, a Pod and its network.
echo "+cpu +cpuset +memory +pids +io" > /sys/fs/cgroup/cgroup.subtree_control 2>/dev/null
mkdir -p /var/lib/rancher && mount -t tmpfs tmpfs /var/lib/rancher
r k3s-download sh -c 'curl -sfL -o /usr/local/bin/k3s https://github.com/k3s-io/k3s/releases/latest/download/k3s-arm64 && chmod +x /usr/local/bin/k3s && ln -sf k3s /usr/local/bin/kubectl'
(k3s server --disable traefik,metrics-server,local-storage --snapshotter native --write-kubeconfig-mode 644 > /var/log/k3s.log 2>&1 &)
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
r node-ready sh -c 'for i in $(seq 300); do kubectl get nodes 2>/dev/null | grep -qw Ready && exit 0; sleep 1; done; tail -3 /var/log/k3s.log; exit 1'
r pod-ready sh -c 'for i in $(seq 120); do kubectl get serviceaccount default >/dev/null 2>&1 && break; sleep 1; done; kubectl run nginx --image=nginx:alpine >/dev/null && kubectl wait --for=condition=Ready pod/nginx --timeout=400s >/dev/null'
r pod-ip sh -c 'ip=$(kubectl get pod nginx -o jsonpath="{.status.podIP}") && curl -sf -o /dev/null http://$ip/'
r service sh -c 'kubectl expose pod nginx --port 80 >/dev/null && ip=$(kubectl get svc nginx -o jsonpath="{.spec.clusterIP}") && for i in $(seq 60); do curl -sf -o /dev/null http://$ip/ && exit 0; sleep 1; done; exit 1'
