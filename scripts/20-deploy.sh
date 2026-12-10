
#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

ARGOCD_VERSION="v3.6.1"
ARGOCD_NAMESPACE="argocd"
APP_NAMESPACE="quote-api"
APP_NAME="quote-api"

k() {
    docker compose exec -T toolbox kubectl "$@"
}

echo "[INFO] Checking Kubernetes cluster..."
k get nodes

echo "[INFO] Configuring Traefik high availability..."

k apply -f /workspace/infrastructure/traefik-config.yaml

echo "[INFO] Waiting for Traefik configuration..."

k wait deployment/traefik \
    -n kube-system \
    --for=jsonpath='{.spec.replicas}'=2 \
    --timeout=300s

k rollout status deployment/traefik \
    -n kube-system \
    --timeout=300s

k wait deployment/traefik \
    -n kube-system \
    --for=jsonpath='{.status.availableReplicas}'=2 \
    --timeout=300s

k get pods -n kube-system \
    -l app.kubernetes.io/name=traefik -o wide
    
echo "[INFO] Creating ArgoCD namespace..."
k create namespace "$ARGOCD_NAMESPACE" \
    --dry-run=client -o yaml | k apply -f -

echo "[INFO] Installing ArgoCD ${ARGOCD_VERSION}..."
k apply \
    -n "$ARGOCD_NAMESPACE" \
    --server-side \
    --force-conflicts \
    -f "https://raw.githubusercontent.com/argoproj/argo-cd/${ARGOCD_VERSION}/manifests/install.yaml"

echo "[INFO] Waiting for Application CRD..."
k wait \
    --for=condition=Established \
    crd/applications.argoproj.io \
    --timeout=120s

echo "[INFO] Waiting for ArgoCD deployments..."
k wait \
    --namespace "$ARGOCD_NAMESPACE" \
    --for=condition=Available \
    deployment --all \
    --timeout=600s

echo "[INFO] Waiting for ArgoCD application controller..."
k rollout status \
    statefulset/argocd-application-controller \
    -n "$ARGOCD_NAMESPACE" \
    --timeout=600s

echo "[INFO] Creating ArgoCD Application..."
k apply -f /workspace/argocd/application.yaml

echo "[INFO] Waiting for Application synchronization..."
k wait \
    -n "$ARGOCD_NAMESPACE" \
    --for=jsonpath='{.status.sync.status}'=Synced \
    "application/${APP_NAME}" \
    --timeout=600s

echo "[INFO] Waiting for Application health..."
k wait \
    -n "$ARGOCD_NAMESPACE" \
    --for=jsonpath='{.status.health.status}'=Healthy \
    "application/${APP_NAME}" \
    --timeout=600s

echo "[INFO] Checking application deployment..."
k rollout status \
    "deployment/${APP_NAME}" \
    -n "$APP_NAMESPACE" \
    --timeout=300s

echo "[INFO] Checking application resources..."
k get deployment,pods,svc,ingress,hpa,pdb \
    -n "$APP_NAMESPACE" -o wide

echo "[INFO] Deployment completed."
