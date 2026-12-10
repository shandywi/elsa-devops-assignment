# CI/CD Migration Notes — GitLab CI to GitHub Actions

## Overview

The legacy GitLab CI pipeline was migrated to GitHub Actions while preserving its core objectives: application testing, static code analysis, container image publishing, and controlled deployment.

The migration focuses on security, reproducibility, reliability, and GitOps-based delivery rather than directly translating the existing pipeline.

## 1. Migration Summary

| Legacy GitLab CI | GitHub Actions Implementation | Rationale |
|---|---|---|
| SonarQube with `allow_failure: true` | Semgrep with `--error` and `--strict` | Enforce a blocking security quality gate. |
| Unit test failures ignored | Mandatory Go unit tests | Prevent defective code from being published. |
| Node.js 16 | Go version defined in `go.mod` | Align CI with the application runtime. |
| `npm install` | `go mod download` and `go mod verify` | Improve dependency consistency and integrity verification. |
| Docker-in-Docker | Docker Buildx | Simplify container builds and support multiple architectures. |
| GitLab Container Registry | GitHub Container Registry | Integrate image publishing with GitHub's native authentication. |
| Registry username and password | Built-in `GITHUB_TOKEN` | Reduce long-lived credential management. |
| Mutable `latest` image tag | Git commit SHA | Improve traceability and enable deterministic rollback. |
| Hardcoded AWS credentials | No AWS credentials required | Eliminate unnecessary credentials from the local assignment. |
| Stored kubeconfig and `kubectl set image` | ArgoCD and Helm | Maintain Git as the source of truth and avoid direct cluster modifications from CI. |
| Master branch trigger | Main branch with path filters | Avoid unnecessary application builds for unrelated changes. |

## 2. Pipeline Design

The GitHub Actions workflow consists of three jobs:

- **Go Quality Checks:** Dependency verification, formatting validation, static analysis using `go vet`, and unit testing.
- **Semgrep SAST:** Static security analysis using the Go ruleset. Findings and relevant scanner errors fail the job.
- **Build and Publish Image:** Multi-architecture container image build and publication to GHCR using the Git commit SHA.

The build and publish job depends on both quality-check jobs. If either job fails, image publication is blocked.

## 3. Secrets and Variables Migration

For a real production migration, I would first inventory existing GitLab CI/CD variables, classify sensitive and non-sensitive values, and identify their environment scopes.

| GitLab Variable | Target Approach |
|---|---|
| `AWS_ACCESS_KEY_ID` | Replace with GitHub Actions OIDC and IAM role assumption. |
| `AWS_SECRET_ACCESS_KEY` | Replace with short-lived AWS STS credentials. |
| `AWS_DEFAULT_REGION` | GitHub Actions repository or environment variable. |
| `CI_REGISTRY_USER` | GitHub Actions actor identity. |
| `CI_REGISTRY_PASSWORD` | Built-in `GITHUB_TOKEN` for GHCR. |
| `SONAR_TOKEN` | No longer required for the selected Semgrep CE implementation. |
| `SONAR_HOST_URL` | No longer required. |
| `KUBECONFIG_CONTENT` | Remove from CI; delegate deployment to ArgoCD. |
| `IMAGE_NAME` | Non-sensitive workflow environment variable. |

For production workloads, AWS IAM trust policies should restrict OIDC access to approved repositories, branches, and environments. GitHub Environments can provide approval controls and environment-specific secrets where necessary.

Existing long-lived credentials should be rotated or revoked after migration and successful validation. Real secrets must never be committed to source control.

## 4. GitOps Deployment Strategy

The legacy pipeline directly modified the production Deployment using `kubectl set image`.

The new approach separates CI from CD:

- GitHub Actions builds, validates, and publishes the container image.
- The Helm chart defines the desired image tag and application configuration.
- ArgoCD reconciles the Kubernetes cluster against the desired state stored in Git.

For this assignment, the Helm image tag is explicitly updated in Git. In production, this process could be automated through a controlled GitOps promotion workflow with pull requests and environment approvals.

Rollback can be performed by reverting the desired image tag in Git to a previously validated version.

## 5. Security and Design Decisions

- Read-only repository permissions are used for testing and static analysis.
- Package write permissions are restricted to the image publishing job.
- Checkout credentials are not persisted.
- Container images use commit SHA-based tags rather than a floating latest tag.
- Semgrep Community Edition avoids introducing additional infrastructure or external authentication requirements.
- The Semgrep engine version is pinned. For stronger reproducibility, production rulesets should also be version-controlled.
- Direct Kubernetes access from the CI pipeline is not required.

## 6. Deferred Enhancements

The following enhancements are outside the current implementation scope:

- Trivy container vulnerability scanning.
- Cosign image signing and signature verification.
- Automated GitOps image promotion.
- Full commit SHA pinning of third-party GitHub Actions.

These can be introduced incrementally without changing the overall CI/CD architecture.

## SAST Findings and Remediation

The initial Semgrep execution identified two blocking findings and correctly prevented container image publication.

| Finding | Resolution | Justification |
|---|---|---|
| Non-cryptographic random number generation | Replaced `math/rand/v2` with `crypto/rand` | Adopted a secure random number generator while preserving application behavior. |
| HTTP server without TLS | Applied a rule-specific inline exception | Plain HTTP is intentional for the local Kubernetes lab. Production TLS termination is intended to be handled at the ingress layer. |

The exception is limited to the specific HTTP server invocation. All other security rules remain enabled.

The pipeline retains its blocking security gate through `--error`, `--strict`, and explicit job dependencies. No failure-bypass mechanism was introduced.