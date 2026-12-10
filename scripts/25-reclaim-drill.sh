
#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

NAMESPACE="quote-api"
APP_NAME="quote-api"
SELECTOR="app.kubernetes.io/name=quote-api,app.kubernetes.io/instance=quote-api"
URL="http://localhost:8080/api/quote"

SPOT_NODE=""
MONITOR_PID=""
CORDONED=false
HTTP_LOG=$(mktemp)

k() {
    docker compose exec -T --interactive=false toolbox kubectl "$@"
}

stop_monitor() {
    if [[ -n "$MONITOR_PID" ]]; then
        kill "$MONITOR_PID" 2>/dev/null || true
        wait "$MONITOR_PID" 2>/dev/null || true
        MONITOR_PID=""
    fi
}

cleanup() {
    local rc=$?

    stop_monitor

    if [[ "$CORDONED" == true ]]; then
        echo "[INFO] Restoring node ${SPOT_NODE}..."
        k uncordon "$SPOT_NODE" || rc=1
    fi

    rm -f "$HTTP_LOG"
    exit "$rc"
}

trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

has_ready_pod() {
    local states

    states=$(k get pods \
        -n "$NAMESPACE" \
        -l "$SELECTOR" \
        --field-selector "spec.nodeName=$1" \
        -o jsonpath='{range .items[*]}{.metadata.deletionTimestamp}{"|"}{.status.conditions[?(@.type=="Ready")].status}{"\n"}{end}')

    grep -Fxq '|True' <<< "$states"
}

echo "[INFO] Checking initial deployment..."
k rollout status deployment/"$APP_NAME" \
    -n "$NAMESPACE" --timeout=300s

k get pods -n "$NAMESPACE" -o wide
k get pdb -n "$NAMESPACE"

echo "[INFO] Checking on-demand placement..."
ON_DEMAND_NODE=$(k get nodes \
    -l acme.io/capacity=on-demand \
    -o jsonpath='{.items[0].metadata.name}')

if ! has_ready_pod "$ON_DEMAND_NODE"; then
    echo "[FAIL] No ready pod on on-demand node."
    exit 1
fi

echo "[INFO] Selecting a spot node hosting Quote API..."

SPOT_NODES=$(k get nodes \
    -l acme.io/capacity=spot \
    -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}')

while IFS= read -r node; do
    [[ -n "$node" ]] || continue

    if [[ "$(k get node "$node" -o jsonpath='{.spec.unschedulable}')" == "true" ]]; then
        continue
    fi

    if has_ready_pod "$node"; then
        SPOT_NODE="$node"
        break
    fi
done <<< "$SPOT_NODES"

if [[ -z "$SPOT_NODE" ]]; then
    echo "[FAIL] No eligible spot node hosting Quote API."
    exit 1
fi

echo "[INFO] Selected spot node: $SPOT_NODE"

echo "[INFO] Checking endpoint before disruption..."
curl -fsS --max-time 5 "$URL"
echo

echo "[INFO] Checking Traefik readiness..."

k wait deployment/traefik \
    -n kube-system \
    --for=jsonpath='{.status.availableReplicas}'=2 \
    --timeout=300s

echo "[INFO] Running 30-second HTTP warm-up..."

for ((i=1; i<=30; i++)); do
    curl -fsS --max-time 5 "$URL" > /dev/null
    sleep 1
done

echo "[INFO] Warm-up completed successfully."

echo "[INFO] Starting continuous HTTP monitoring..."

(
    while true; do
        CODE=$(curl -sS \
            --max-time 3 \
            -o /dev/null \
            -w '%{http_code}' \
            "$URL") || CODE="000"

        printf '%s HTTP %s\n' \
            "$(date '+%Y-%m-%d %H:%M:%S')" \
            "$CODE" | tee -a "$HTTP_LOG"

        sleep 1
    done
) &

MONITOR_PID=$!

sleep 3

echo "[INFO] Draining spot node: $SPOT_NODE"

CORDONED=true

k drain "$SPOT_NODE" \
    --ignore-daemonsets \
    --delete-emptydir-data \
    --timeout=300s

echo "[INFO] Waiting for replacement pods..."

RECOVERED=false

for ((i=0; i<60; i++)); do
    read -r DESIRED READY <<< "$(k get deployment "$APP_NAME" \
        -n "$NAMESPACE" \
        -o jsonpath='{.spec.replicas}{" "}{.status.readyReplicas}')"

    if [[ "${READY:-0}" -ge "${DESIRED:-3}" ]] \
        && [[ "${DESIRED:-0}" -ge 3 ]]; then
        RECOVERED=true
        break
    fi

    sleep 5
done

if [[ "$RECOVERED" != true ]]; then
    echo "[FAIL] Deployment did not recover."
    exit 1
fi

echo "[INFO] Pod placement after drain..."
k get pods -n "$NAMESPACE" -o wide

if [[ -n "$(k get pods \
    -n "$NAMESPACE" \
    -l "$SELECTOR" \
    --field-selector "spec.nodeName=$SPOT_NODE" \
    -o name)" ]]; then
    echo "[FAIL] Quote API pods remain on drained node."
    exit 1
fi

if ! has_ready_pod "$ON_DEMAND_NODE"; then
    echo "[FAIL] On-demand replica unavailable after drain."
    exit 1
fi

echo "[INFO] Checking application after recovery..."
curl -fsS --max-time 5 "$URL"
echo

sleep 5

stop_monitor

echo "[INFO] HTTP monitoring summary..."

TOTAL=$(wc -l < "$HTTP_LOG")
SUCCESS=$(grep -c 'HTTP 200$' "$HTTP_LOG" || true)
FAILED=$((TOTAL - SUCCESS))

echo "Total requests: $TOTAL"
echo "Successful requests: $SUCCESS"
echo "Failed requests: $FAILED"

echo "[INFO] Restoring spot node..."
k uncordon "$SPOT_NODE"
CORDONED=false

k get nodes -L acme.io/capacity
k get pods -n "$NAMESPACE" -o wide
k get hpa,pdb -n "$NAMESPACE"

if [[ "$TOTAL" -eq 0 || "$FAILED" -ne 0 ]]; then
    echo "[FAIL] HTTP availability check failed."
    exit 1
fi

echo "[PASS] Spot reclaim drill completed successfully."
