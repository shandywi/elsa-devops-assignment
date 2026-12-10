# Part 3 — Kubernetes Troubleshooting

## Overview

The provided Kubernetes manifests contained multiple independent issues affecting pod scheduling, container initialization, application health, service discovery, and network connectivity.

The initial deployment showed all three application pods in a `Pending` state. I reviewed the workload specifications and addressed the underlying issues while preserving the original node labels, GPU taint, and default-deny NetworkPolicy.

## 1. Excessive Memory Requests and Limits

**Symptom:** Both web pods remained in a Pending state.

**Diagnostic commands:**

```bash
kubectl get pods -n troubleshoot -o wide
kubectl describe pods -n troubleshoot -l app=web
kubectl describe nodes
```

**Root cause:** The web deployment requested 16Gi of memory per container, exceeding the available schedulable memory in the local cluster.

**Fix:** Reduced the memory request to 64Mi and the memory limit to 128Mi, appropriate starting values for a lightweight NGINX workload in this lab.

## 2. Invalid Container Image Tag

**Potential symptom:** ImagePullBackOff or ErrImagePull after scheduling.

**Diagnostic commands:**

```bash
kubectl get deployment web -n troubleshoot -o yaml
kubectl describe pods -n troubleshoot -l app=web
```

**Root cause:** The original manifest referenced `nginx:1.25.99`, an invalid image tag.

**Fix:** Replaced it with `nginx:1.28-alpine`.

The Alpine-based image was selected to keep the container footprint small.

## 3. Incorrect ConfigMap Reference

**Potential symptom:** Volume mount failure preventing container startup.

**Diagnostic commands:**

```bash
kubectl get configmap -n troubleshoot
kubectl get deployment web -n troubleshoot -o yaml
kubectl describe pods -n troubleshoot -l app=web
```

**Root cause:** The deployment referenced `web-conf`, while the actual ConfigMap was named `web-config`.

**Fix:** Updated the volume configuration to reference `web-config`.

## 4. Incorrect Liveness and Readiness Probes

**Potential symptom:** Unhealthy probe events, container restarts, and pods failing to become Ready.

**Diagnostic commands:**

```bash
kubectl describe deployment web -n troubleshoot
kubectl describe pods -n troubleshoot -l app=web
```

**Root cause:** Both probes targeted port 8080, while NGINX listened on port 80.

**Fix:** Updated both HTTP probes to use port 80.

## 5. Incorrect Service Selector

**Potential symptom:** The Service has no ready endpoints.

**Diagnostic commands:**

```bash
kubectl get svc web-svc -n troubleshoot -o yaml
kubectl get pods -n troubleshoot --show-labels
kubectl get endpoints web-svc -n troubleshoot
```

**Root cause:** The Service selected `app: webapp`, while the deployment's pods were labeled `app: web`.

**Fix:** Updated the Service selector to `app: web`.

## 6. Incorrect Service Target Port

**Potential symptom:** HTTP requests fail despite the presence of Service endpoints.

**Diagnostic commands:**

```bash
kubectl get svc web-svc -n troubleshoot -o yaml
kubectl get deployment web -n troubleshoot -o yaml
```

**Root cause:** The Service forwarded traffic to port 8080 instead of the NGINX listening port.

**Fix:** Changed the Service targetPort to 80.

## 7. Incorrect GPU Node Selector

**Symptom:** The AI inference pod remained Pending.

**Diagnostic commands:**

```bash
kubectl describe pods -n troubleshoot -l app=ai-inference
kubectl get nodes -L acme.io/node-type
```

**Root cause:** The workload selected `node-type: gpu`, but the actual GPU node label was `acme.io/node-type: gpu`.

**Fix:** Updated the workload's nodeSelector to match the existing GPU node label.

## 8. Missing GPU Toleration

**Symptom:** The AI inference workload could not be scheduled onto the GPU node.

**Diagnostic commands:**

```bash
kubectl describe pods -n troubleshoot -l app=ai-inference
kubectl get nodes -l acme.io/node-type=gpu -o yaml
```

**Root cause:** The GPU node had the `nvidia.com/gpu=true:NoSchedule` taint, but the workload did not have a matching toleration.

**Fix:** Added a specific toleration matching the existing taint.

The original GPU node labels and taint were preserved.

## 9. NetworkPolicy Blocking Required Traffic

**Potential symptom:** DNS resolution failures or HTTP connection timeouts during the smoke test.

**Diagnostic commands:**

```bash
kubectl get networkpolicy -n troubleshoot -o yaml
kubectl get pods -n kube-system -l k8s-app=kube-dns
kubectl get endpoints web-svc -n troubleshoot
```

**Root cause:** The default-deny NetworkPolicy isolated both ingress and egress traffic, preventing the smoke-test client from resolving the Service hostname and reaching the web application.

**Fix:** Added two least-privilege NetworkPolicies:

- `allow-smoke-client-egress`: Allows DNS traffic to CoreDNS on TCP/UDP port 53 and HTTP traffic to web pods on TCP port 80.
- `allow-web-ingress-from-smoke-client`: Allows incoming HTTP traffic from pods labeled `app: smoke-client` on TCP port 80.

The original default-deny NetworkPolicy remains intact. No unrestricted ingress or egress rules were introduced.

## Verification

The corrected manifests are stored in `troubleshoot/fixed-app.yaml`.

The original broken manifests, preparation script, smoke-test Job, and verification script are preserved.

To deploy the corrected workloads and execute the official verification:

```bash
./scripts/30-troubleshoot.sh
```

The official verifier checks:

1. The default-deny NetworkPolicy remains present.
2. Existing Spot, on-demand, and GPU node labels and taints remain intact.
3. The web deployment completes its rollout.
4. The AI inference deployment completes its rollout.
5. The AI inference pod runs on the GPU node.
6. The web Service has ready endpoints.
7. The in-cluster smoke test successfully retrieves the expected response.

The verification completed successfully with a `PASS` result.

## Design Decisions and Trade-offs

- Preserved the original broken manifests to maintain a clear comparison between the initial configuration and the corrected implementation.
- Fixed workload configurations rather than modifying infrastructure labels or taints.
- Used narrowly scoped NetworkPolicies instead of removing network isolation.
- Selected conservative resource requests and limits suitable for the local lab. Production values should be established through workload measurements.
- Automated the deployment of corrected manifests and the official verification process through an idempotent numbered script.
- Identified additional configuration defects through manifest inspection, rather than claiming that every potential failure was individually reproduced.

## Conclusion

The troubleshooting challenge was resolved by correcting independent failures across scheduling, container configuration, health checks, Service routing, and network security while preserving the original infrastructure constraints.