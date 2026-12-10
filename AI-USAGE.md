# AI Usage Disclosure

## Tools Used

ChatGPT was used as an engineering assistant and technical mentor throughout this assignment.

AI assistance covered:

- Local Kubernetes architecture and bootstrap configuration.
- Go application implementation and containerization.
- Helm chart configuration and Kubernetes scheduling.
- ArgoCD deployment automation.
- Horizontal Pod Autoscaler and PodDisruptionBudget configuration.
- Kubernetes troubleshooting and NetworkPolicy design.
- GitHub Actions migration and Semgrep integration.
- Operations questions and technical documentation.

I used AI-generated suggestions as a starting point and applied the changes incrementally in my local environment.

## Representative Prompts

The following are paraphrased examples of prompts used during the implementation.

1. **Helm Chart Design**

   "Why not use `helm create` instead of creating the Helm chart manually from scratch?"

   This helped establish a conventional Helm chart structure while retaining control over application-specific configurations and avoiding unnecessary implementation effort.

2. **GitOps Image Promotion**

   "Container image tags change with every build. How should we manage image version updates in a real-world ArgoCD deployment without introducing configuration drift?"

   This helped define the separation between CI and CD, commit SHA-based image tagging, and declarative image promotion through Git.

3. **Public Container Registry Access**

   "The container package has been published to GHCR, but unauthenticated GitHub users cannot see it. How can we verify that the image is publicly accessible without authentication?"

   This helped ensure that the reviewer could pull the application image without additional credentials or manual configuration.

## Example of Suboptimal AI Output

During the Semgrep remediation process, the initial AI suggestion was to place a rule-specific `nosemgrep` annotation at the end of the HTTP server invocation.

However, the subsequent GitHub Actions execution still reported the TLS-related finding.

The next corrective step was to place the exact rule-specific annotation immediately above the detected code and verify that the intended changes were present in the Git repository. The subsequent pipeline passed.

I also questioned why a source-code comment could make the security pipeline pass. This clarified that suppressing a finding does not remediate the underlying security condition.

The HTTP server remains intentionally unencrypted in the local lab. The exception and its production implications are documented in the migration notes. The remaining security rules and blocking pipeline behavior are preserved.

## AI Guardrails and Governance

During the finalization stage, repository-level AI engineering guardrails were formalized in `AGENTS.md`.

These guardrails establish expectations for:

- Secure code generation.
- Least-privilege access.
- Protection of existing security controls.
- Human approval for destructive operations and security exceptions.
- Verification of AI-generated recommendations.
- Accurate reporting of validation results.
- Preservation of assignment requirements.

Several validation controls were already applied throughout the implementation, including unit tests, Semgrep security scanning, Helm validation, Kubernetes dry runs, and the original troubleshooting verifier.

The repository-level instructions formalize these practices for subsequent AI-assisted development.

Instruction-based guardrails are not considered a security boundary. Technical enforcement, restricted permissions, automated quality gates, and human review remain necessary.

## Validation Approach

AI-assisted implementations were validated incrementally through:

- Go unit tests.
- Docker image builds.
- Helm lint and rendered manifest inspection.
- Kubernetes server-side dry runs.
- Actual ArgoCD synchronization and workload deployment.
- Spot node drain and HTTP availability monitoring.
- The original troubleshooting verification script.
- GitHub Actions execution and SAST failure investigation.

AI was used to accelerate implementation and provide explanations, while actual execution results were used to evaluate the proposed solutions.

Known limitations and deferred improvements are documented in the README and migration notes.