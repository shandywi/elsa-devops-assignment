
#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

trap 'echo "[FAIL] Execution failed at line $LINENO" >&2' ERR

echo "[INFO] Starting environment and waiting for bootstrap..."

docker compose up -d --wait --wait-timeout 600

echo "[INFO] Kubernetes cluster is ready."

echo "[INFO] Running Part 2: GitOps deployment..."
bash scripts/20-deploy.sh

echo "[INFO] Running Part 2: Spot reclaim drill..."
bash scripts/25-reclaim-drill.sh

echo "[INFO] Running Part 3: Troubleshooting challenge..."
bash scripts/30-troubleshoot.sh

echo "[INFO] Performing final application check..."
curl -fsS --max-time 10 http://localhost:8080/api/quote
echo

echo ""
echo "========================================"
echo "[PASS] All local assignment checks passed"
echo "========================================"
