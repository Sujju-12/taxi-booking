# Security tooling

Gitleaks detects secrets; OWASP Dependency-Check audits Java dependencies; SonarQube provides SAST/code quality; Trivy scans files, images and Kubernetes/IaC; Checkov scans IaC; OWASP ZAP tests a running non-production web target; Syft generates an SBOM; Cosign signs images; Kubescape assesses Kubernetes posture; Kyverno enforces admission policies.

## Safety
- Never commit secrets, API tokens, AWS keys, private keys or signing material.
- Use Jenkins Credentials and cloud IAM roles/OIDC.
- Start cluster policies in audit mode; enforce only after testing.
- Store NVD API keys in Jenkins Credentials, not this repository.
- Run ZAP only against systems you own and isolated non-production deployments.
- Pin verified scanner image digests before production use.
- Triage findings and use narrowly scoped, documented, time-bound suppressions.
