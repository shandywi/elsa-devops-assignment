
#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

k() {
    docker compose exec -T toolbox kubectl "$@"
}

echo "[INFO] Applying fixed troubleshooting manifests..."

k apply -f /workspace/troubleshoot/fixed-app.yaml

echo "[INFO] Waiting for web deployment..."

k rollout status deployment/web \
    -n troubleshoot \
    --timeout=300s

echo "[INFO] Waiting for AI inference deployment..."

k rollout status deployment/ai-inference \
    -n troubleshoot \
    --timeout=300s

echo "[INFO] Checking pod placement..."

k get pods -n troubleshoot -o wide

echo "[INFO] Checking network policies..."

k get networkpolicy -n troubleshoot

echo "[INFO] Running official ELSA verification..."

docker compose exec -T toolbox \
    sh /workspace/troubleshoot/verify.sh

echo "[PASS] Troubleshooting challenge completed."
