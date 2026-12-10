# ELSA — DevOps Engineer Take-Home Assignment

A reproducible local Kubernetes platform demonstrating GitOps delivery, mixed-capacity workload scheduling, container security, CI/CD migration, and Kubernetes troubleshooting.

## Architecture

```mermaid
flowchart TD
    GitHub[GitHub Repository]
    CI[GitHub Actions]
    GHCR[GitHub Container Registry]
    Host[Local Host :8080]

    GitHub --> CI
    CI -->|Tests and Semgrep| GHCR

    subgraph Docker["Docker Compose Environment"]
        Toolbox["Toolbox: kubectl, Helm, Terraform, k6"]

        subgraph K3D["k3d / k3s Cluster"]
            ControlPlane[Control Plane]
            ArgoCD[ArgoCD]
            Ingress[Traefik Ingress]
            Service[Quote API Service]
            HPA[Horizontal Pod Autoscaler]
            PDB[PodDisruptionBudget]

            subgraph Workers["Worker Node Pools"]
                Spot1["Spot Worker 1"]
                Spot2["Spot Worker 2"]
                OD["On-Demand Worker"]
                GPU["GPU Worker"]
            end

            Spot1 --> Pod1[Quote API]
            Spot2 --> Pod2[Quote API]
            OD --> Pod3[Quote API]
            GPU --> AI[Simulated AI Inference]

            Service --> Pod1
            Service --> Pod2
            Service --> Pod3

            Ingress --> Service
            ArgoCD --> Service
            ArgoCD --> HPA
            ArgoCD --> PDB
            HPA -. Scaling .-> Pod1
            HPA -. Scaling .-> Pod2
            HPA -. Scaling .-> Pod3
        end

        Toolbox -->|Bootstrap and verification| ControlPlane
    end

    GitHub -->|Helm desired state| ArgoCD
    GHCR -->|SHA-tagged image| Pod1
    GHCR --> Pod2
    GHCR --> Pod3
    Host --> Ingress
```

The diagram illustrates the intended initial placement. Actual pod placement is determined by the Kubernetes scheduler.

## Quick Start

### Prerequisites

- Docker Engine or Docker Desktop
- Docker Compose v2 or compatible
- Git, Bash, and curl
- Internet access for downloading public images and dependencies
- Recommended: at least 4 CPU cores and 8 GB of available Docker memory

No cloud account or locally installed Kubernetes tools are required.

```bash
git clone https://github.com/shandywi/elsa-devops-assignment.git
cd elsa-devops-assignment
docker compose up -d
./scripts/run-all.sh
```

Access the Quote API:

```bash
curl http://localhost:8080/api/quote
```

Example response:

```json
{"quote":"Never stop learning."}
```

## Implementation Scope

| Part | Description | Status |
|---|---|---|
| 1 | Build and publish Quote API | Implemented |
| 2 | GitOps deployment and Spot reclaim | Implemented |
| 3 | Kubernetes troubleshooting | Implemented |
| 4 | GitLab CI to GitHub Actions migration | Implemented |
| 5 | Karpenter and Cloudflare IaC | Not implemented |
| 6 | Load testing and observability | Not implemented |
| 7 | Production operations questions | Implemented |

Part 4 was selected as the required hands-on track. Parts 5 and 6 were deferred to prioritize the completeness and reliability of the core requirements.

## Application

The Quote API is implemented in Go and exposes:

| Endpoint | Purpose |
|---|---|
| `/healthz` | Liveness probe |
| `/readyz` | Readiness probe |
| `/metrics` | Prometheus metrics |
| `/api/quote` | Random motivational quote with simulated CPU workload |

Container images are built using a multi-stage Dockerfile, run as a non-root user, and are published to GHCR using Git commit SHA tags.

Container registry:

https://github.com/shandywi/elsa-devops-assignment/pkgs/container/elsa-quote-api

Only the application API path is exposed through the local Ingress. Health and metrics endpoints remain accessible internally.

## Script Reference

| Script | Description |
|---|---|
| `scripts/10-bootstrap.sh` | Creates or starts the k3d cluster, configures Kubernetes access, and prepares node labels and taints. Automatically executed by Docker Compose. |
| `scripts/20-deploy.sh` | Installs ArgoCD and deploys the Quote API through a GitOps Application. |
| `scripts/25-reclaim-drill.sh` | Drains a Spot node, monitors HTTP availability, verifies pod recovery, and restores the node. |
| `scripts/30-troubleshoot.sh` | Deploys corrected workloads and executes the original troubleshooting verifier. |
| `scripts/run-all.sh` | Waits for infrastructure readiness and executes all local deployment and verification steps. |

## Design Decisions and Trade-offs

### Local Infrastructure

- k3d provides a lightweight Kubernetes environment with one control plane and four workers.
- k3s provides Traefik, Metrics Server, and NetworkPolicy enforcement without additional installation.
- A toolbox container provides consistent tooling across reviewer environments.
- Docker socket access simplifies local cluster provisioning but grants significant access to the Docker host. This design is intended only for the local lab.

### GitOps Delivery

- ArgoCD reconciles the Helm chart stored in Git.
- Application configuration and image versions are managed declaratively.
- Image promotion uses an explicit Git SHA tag update.
- CI does not require Kubernetes cluster credentials.
- Replica management is delegated to HPA to avoid conflicting reconciliation.

### Workload Scheduling

- Required node affinity restricts Quote API workloads to Spot and on-demand nodes.
- Preferred node affinity favors Spot capacity.
- Capacity topology spread balances workloads between capacity types.
- Soft hostname topology spread permits rescheduling when a worker becomes unavailable.
- GPU workloads use dedicated node selection and toleration.

The scheduling policy targets at least one on-demand replica during normal initial placement. Kubernetes scheduling constraints do not guarantee that this distribution is continuously maintained during scale-down or every failure scenario. A dedicated on-demand baseline Deployment would provide stronger placement guarantees in production.

### Availability

- HPA maintains between 3 and 10 replicas with a 70% CPU utilization target.
- PDB allows a maximum of one unavailable replica during voluntary disruptions.
- Readiness probes prevent unready application containers from receiving normal Service traffic.
- The reclaim drill demonstrates graceful node draining and sampled HTTP availability, not every possible involuntary Spot failure.

### Security

- Multi-stage container builds with a minimal runtime image.
- Non-root execution, read-only root filesystem, dropped Linux capabilities, and disabled privilege escalation.
- Semgrep findings block image publication.
- The intentional local HTTP server exception is limited to a specific Semgrep rule and documented in the migration notes.
- Troubleshooting workloads retain default-deny NetworkPolicy with narrowly scoped allow rules.
- External production traffic would use TLS termination at the ingress layer. Backend TLS or mTLS can be added where required.

## CI/CD Pipeline

```mermaid
flowchart TD
    Push[Application or Workflow Change]
    Push --> Test[Go Quality Checks]
    Push --> SAST[Semgrep SAST]
    Test --> Gate{Both Jobs Pass?}
    SAST --> Gate
    Gate -->|Yes| Build[Build and Publish Image]
    Gate -->|No| Block[Block Image Publication]
    Build --> GHCR[GHCR SHA-tagged Image]
    GHCR --> Promote[Update Helm Image Tag in Git]
    Promote --> ArgoCD[ArgoCD Reconciliation]
    ArgoCD --> Kubernetes[Kubernetes Rolling Update]
```
### Findings from Clean Environment Testing

End-to-end and repeated execution testing identified several reliability issues:

- **Ingress single point of failure:** The default single-replica Traefik deployment caused HTTP interruptions during Spot node draining. Traefik was configured with two replicas, pod anti-affinity, and a PodDisruptionBudget.
- **Infrastructure readiness:** Infrastructure initialization required explicit Traefik readiness checks before application deployment and disruption testing.
- **Network convergence:** An HTTP warm-up period was introduced before the reclaim drill.
- **Script idempotency:** Docker Compose's interactive stdin behavior interfered with Spot node selection during repeated execution. Non-interactive execution resolved the issue.

These improvements were introduced based on actual testing rather than assumptions. The reclaim drill retains strict HTTP availability checks without ignoring failed requests.

Workflow runs:

https://github.com/shandywi/elsa-devops-assignment/actions

## Verification

Check infrastructure and application resources:

```bash
docker compose ps
docker compose exec -T toolbox kubectl get nodes -L acme.io/capacity,acme.io/node-type
docker compose exec -T toolbox kubectl get applications -n argocd
docker compose exec -T toolbox kubectl get pods,hpa,pdb -n quote-api -o wide
```

Run individual verification steps:

```bash
./scripts/25-reclaim-drill.sh
./scripts/30-troubleshoot.sh
```

The troubleshooting verifier must report `PASS`.

## Troubleshooting Notes

### 1. Port conflicts

The local environment uses ports 8080 and 6550. Ensure these ports are available before starting the cluster.

### 2. Insufficient Docker resources

If cluster provisioning or workload scheduling fails, inspect Docker memory allocation and Kubernetes scheduling events. Increase available resources if necessary.

```bash
docker compose logs toolbox
docker compose exec -T toolbox kubectl get events -A --sort-by=.lastTimestamp
```

### 3. Image pull or architecture issues

Verify internet connectivity, public GHCR package visibility, and host architecture compatibility.

The application image is built for both linux/amd64 and linux/arm64.

## Environment Cleanup

The following commands remove the dedicated assignment cluster and its workloads:

```bash
docker compose exec -T toolbox k3d cluster delete elsa
docker compose down
```

## Additional Documentation

- [TROUBLESHOOTING.md](TROUBLESHOOTING.md) — Kubernetes root causes, fixes, and verification.
- [MIGRATION-NOTES.md](MIGRATION-NOTES.md) — CI/CD migration and security decisions.
- [OPS-ANSWERS.md](OPS-ANSWERS.md) — Production operations scenarios.
- [AI-USAGE.md](AI-USAGE.md) — AI assistance and validation approach.

## Proposed Production AWS Architecture

The following architecture illustrates how the local Kubernetes solution could evolve into a production-ready AWS environment.

```mermaid
flowchart TD
    Users["Web / Mobile Clients"]
    CF["Cloudflare<br/>DNS, CDN, WAF, DDoS Protection"]
    Git["GitHub Repository"]
    CI["GitHub Actions<br/>Tests, SAST, Image Build"]
    GHCR["GHCR<br/>SHA-tagged Images"]

    Users -->|HTTPS| CF
    Git --> CI
    CI --> GHCR

    subgraph AWS["AWS Region"]
        subgraph VPC["Multi-AZ VPC"]
            subgraph Public["Public Subnets"]
                ALB["Application Load Balancer<br/>ACM Certificate"]
            end

            subgraph Private["Private Subnets"]
                subgraph EKS["Amazon EKS Cluster"]
                    Ingress["Ingress and Service Configuration"]
                    LBC["AWS Load Balancer Controller"]
                    Argo["ArgoCD"]
                    HPA["Horizontal Pod Autoscaler"]
                    Karpenter["Karpenter"]
                    ESO["External Secrets Operator"]

                    subgraph System["On-Demand System Node Group"]
                        Controllers["Platform Controllers"]
                    end

                    subgraph OD["On-Demand Application Nodes"]
                        Baseline["Quote API Baseline Replicas"]
                    end

                    subgraph Spot["Spot-Preferred NodePool"]
                        Elastic["Quote API Elastic Replicas"]
                    end

                    subgraph GPU["GPU NodePool"]
                        Inference["AI Inference Workloads"]
                    end

                    subgraph OBS["Observability"]
                        Prom["Prometheus"]
                        Grafana["Grafana"]
                        Alert["Alertmanager"]
                    end

                    Ingress -. Defines routing .-> LBC
                    LBC -. Reconciles .-> ALB

                    ALB -->|IP Targets| Baseline
                    ALB -->|IP Targets| Elastic

                    Argo -. Reconciles .-> Ingress
                    Argo -. Deploys .-> Baseline
                    Argo -. Deploys .-> Elastic

                    HPA -. Scales .-> Elastic
                    Karpenter -. Provisions .-> Spot
                    Karpenter -. Provisions .-> GPU

                    Baseline -. Metrics .-> Prom
                    Elastic -. Metrics .-> Prom
                    Inference -. Metrics .-> Prom

                    Prom --> Grafana
                    Prom --> Alert
                end
            end

            subgraph Data["Isolated Database Subnets"]
                RDS["Aurora PostgreSQL<br/>Writer and Reader across AZs"]
            end
        end

        SM["AWS Secrets Manager"]
        CW["Amazon CloudWatch"]
        SQS["SQS Interruption Queue"]
        Events["AWS EventBridge"]
    end

    CF -->|HTTPS Full Strict| ALB

    Git -->|Desired State| Argo
    GHCR -->|Image Pull| Baseline
    GHCR -->|Image Pull| Elastic

    Baseline -. Optional Persistence .-> RDS
    Elastic -. Optional Persistence .-> RDS

    SM -->|Pod Identity or IRSA| ESO
    ESO -. Kubernetes Secrets .-> Baseline
    ESO -. Kubernetes Secrets .-> Elastic

    Events --> SQS
    SQS --> Karpenter

    EKS -. Logs .-> CW
```

### Production Design Decisions

- **Edge and ingress:** Cloudflare provides DNS, CDN, WAF, and DDoS protection. HTTPS is enforced between clients, Cloudflare, and the ALB. API responses bypass CDN caching.
- **Network isolation:** EKS worker nodes run in private subnets across multiple Availability Zones. Database workloads use isolated subnets.
- **Baseline availability:** Dedicated on-demand replicas provide a predictable availability baseline, independent of elastic Spot workloads.
- **Cost optimization:** Karpenter provisions Spot-preferred capacity with on-demand fallback for eligible workloads.
- **System reliability:** Critical controllers such as ArgoCD, Karpenter, and External Secrets Operator run on stable on-demand capacity.
- **GPU isolation:** AI inference workloads run on dedicated GPU nodes using node affinity, taints, tolerations, and GPU resource requests.
- **Secrets management:** AWS Secrets Manager provides centralized secret storage, with workload-scoped IAM permissions and External Secrets Operator integration.
- **Observability:** Prometheus, Grafana, Alertmanager, and CloudWatch provide application metrics, dashboards, alerting, and centralized logging.
- **GitOps delivery:** GitHub Actions validates and publishes images, while ArgoCD reconciles the desired state from Git.

### Differences from the Local Implementation

The production design addresses limitations identified during local testing, particularly ingress availability and on-demand replica placement.

Aurora PostgreSQL is included as an optional persistence layer for future stateful application requirements. The current Quote API is stateless and does not require a database.

This architecture is a proposed production design only. No AWS infrastructure has been provisioned as part of this assignment.

## Future Improvements

- Dedicated on-demand baseline capacity.
- Automated GitOps image promotion.
- Container vulnerability scanning and image signing.
- Production Karpenter and Cloudflare infrastructure.
- Prometheus, Grafana, and k6 performance testing.
