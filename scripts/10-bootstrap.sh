
#!/usr/bin/env bash

set -euo pipefail

CLUSTER_NAME="elsa"
NETWORK_NAME="elsa-network"
K3S_IMAGE="rancher/k3s:v1.35.11-k3s1"

export KUBECONFIG="${KUBECONFIG:-/root/.kube/config}"

cd /workspace

echo "[INFO] Checking Docker connectivity..."
docker info > /dev/null

echo "[INFO] Checking starter package..."
test -f troubleshoot/prepare.sh

echo "[INFO] Checking existing Kubernetes cluster..."

CLUSTERS=$(k3d cluster list -o json)

if jq -e --arg name "$CLUSTER_NAME" \
    'any(.[]?; .name == $name)' \
    <<< "$CLUSTERS" > /dev/null; then

    echo "[INFO] Cluster already exists. Reusing cluster."

    k3d cluster start "$CLUSTER_NAME"

else

    echo "[INFO] Creating Kubernetes cluster..."

    k3d cluster create "$CLUSTER_NAME" \
        --image "$K3S_IMAGE" \
        --servers 1 \
        --agents 4 \
        --network "$NETWORK_NAME" \
        --api-port "127.0.0.1:6550" \
        --port "127.0.0.1:8080:80@loadbalancer" \
        --k3s-arg "--tls-san=k3d-${CLUSTER_NAME}-serverlb@server:*" \
        --kubeconfig-update-default=false \
        --kubeconfig-switch-context=false \
        --wait \
        --timeout 300s

fi

echo "[INFO] Configuring Kubernetes access..."

mkdir -p "$(dirname "$KUBECONFIG")"

umask 077

k3d kubeconfig get "$CLUSTER_NAME" > "$KUBECONFIG"

kubectl config set-cluster "k3d-${CLUSTER_NAME}" \
    --server="https://k3d-${CLUSTER_NAME}-serverlb:6443"

echo "[INFO] Waiting for all five nodes..."

for NODE in server-0 agent-0 agent-1 agent-2 agent-3; do
    kubectl wait --for=create \
        "node/k3d-${CLUSTER_NAME}-${NODE}" \
        --timeout=300s
done

kubectl wait \
    --for=condition=Ready \
    nodes --all \
    --timeout=300s

echo "[INFO] Preparing nodepool labels and taints..."

bash troubleshoot/prepare.sh

echo "[INFO] Kubernetes cluster status:"

kubectl get nodes -o wide

echo "[INFO] Bootstrap completed successfully."
