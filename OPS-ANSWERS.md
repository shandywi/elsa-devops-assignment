# Operations Questions

## 1. EKS Upgrade: 1.33 to 1.35

I would perform sequential upgrades: **1.33 → 1.34 → 1.35**, completing and validating each version before proceeding.

**Execution order:**

1. Review EKS Upgrade Insights, deprecated APIs, version compatibility, subnet IP capacity, PDBs, and workload redundancy. Back up critical resources and data.
2. Upgrade prerequisites such as VPC CNI if required for target-version compatibility.
3. Upgrade the EKS control plane to 1.34.
4. Upgrade VPC CNI, CoreDNS, kube-proxy, and EBS/EFS CSI drivers to compatible versions, respecting component-specific dependencies and version skew.
5. Replace or upgrade worker nodes gradually with sufficient surge capacity, respecting PDBs and graceful termination.
6. Validate application availability, error rates, latency, DNS, networking, storage, and scheduling.
7. Repeat for version 1.35.

**Top three risks:**

- Deprecated APIs or incompatible controllers: identify and remediate before upgrading.
- Insufficient capacity or restrictive PDBs: ensure spare capacity and validate eviction behavior.
- Networking, DNS, or storage regressions: validate add-on compatibility and perform staged smoke tests.

Zero downtime is an operational objective, not a guarantee. I would define SLO-based stop conditions and a recovery plan before starting.

## 2. Spot Reclaim Alert Storms

I would separate expected infrastructure interruptions from actual service-impacting incidents.

- Collect interruption events through Karpenter or AWS interruption notifications and correlate them with affected nodes.
- Enrich alerts with cluster, node, node pool, and capacity-type labels.
- Route expected Spot interruptions to a non-paging notification channel.
- Apply time-bounded suppression of node alerts only when a matching interruption is confirmed and replacement is progressing normally.
- Group related notifications through Alertmanager to prevent duplicate pages.
- Page immediately for critical service degradation, unavailable replicas, exhausted capacity, or unexpected on-demand node failures.
- Escalate Spot interruptions when replacement exceeds an acceptable recovery threshold.

I would never suppress all Spot node alerts globally. The objective is to page on actionable availability risks rather than normal infrastructure lifecycle events.

## 3. Cloudflare — Mobile LCP of 5 Seconds

I would first determine whether the bottleneck is origin response time, CDN caching, or frontend rendering.

1. Use Lighthouse, real-user monitoring, and browser waterfalls to identify the LCP element and measure TTFB.
2. Send repeated GET requests to the same URL and inspect `CF-Cache-Status`, `Age`, `Cache-Control`, `Set-Cookie`, and response timing.
3. Investigate `MISS`, `BYPASS`, or `DYNAMIC` responses. HTML is not normally cached by default.
4. Review Cache Rules, rule ordering, cache keys, TTLs, cookies, authorization, and origin cache headers.
5. Enable caching for public, non-personalized HTML with an appropriate TTL. Exclude authenticated pages, personalized responses, and APIs.
6. Validate cache HIT behavior, origin request reduction, and mobile TTFB/LCP improvements.

If LCP remains high, investigate hero image optimization, render-blocking resources, font loading, and client-side JavaScript.

## 4. Secrets Management on Multiple EKS Clusters

I would compare two approaches using AWS Secrets Manager as the source of truth:

| Approach | Trade-off |
|---|---|
| External Secrets Operator (ESO) | Synchronizes external secrets into Kubernetes Secrets. Easy application integration, but creates additional secret copies in the Kubernetes API. |
| Secrets Store CSI Driver with AWS provider | Mounts secrets directly as files without requiring Kubernetes Secret synchronization. Reduces secret duplication but requires applications to support file-based secrets and reload behavior. |

For a startup operating multiple production EKS clusters, I would initially choose **ESO with AWS Secrets Manager** because it provides a consistent GitOps workflow and supports existing applications without requiring extensive code changes.

I would use workload-scoped IAM permissions, EKS Pod Identity or IRSA where supported, encryption at rest, namespace-scoped access, secret rotation, and audit logging. Applications must also have a defined mechanism to reload rotated credentials.

Git would contain only secret references and configuration, never plaintext secret values.