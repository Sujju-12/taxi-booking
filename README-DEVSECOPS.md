# Taxi Booking DevSecOps and GitOps

This starter adds CI security checks and ArgoCD-managed Kubernetes configuration alongside the existing Maven/Tomcat application.

## CI security flow
1. Gitleaks secret scan.
2. Maven build and unit tests.
3. OWASP Dependency-Check.
4. SonarQube SAST when a SonarQube server is configured.
5. Checkov IaC scan.
6. Trivy filesystem, secret, Dockerfile and Kubernetes manifest scans.
7. Docker image build and Trivy image scan.
8. Syft CycloneDX SBOM generation.
9. ECR image push.
10. Optional Cosign signing with a KMS key.
11. Optional OWASP ZAP baseline DAST against a non-production URL.
12. Publish reports and image tag for a reviewed GitOps update.

Jenkins does not deploy to Kubernetes. ArgoCD reconciles manifests from Git.

## Jenkins prerequisites
- Docker CLI and daemon access.
- Maven and Java 8 (the current Maven compiler target is Java 7).
- AWS CLI and least-privilege ECR push permissions.
- Jenkins Pipeline, Credentials Binding and JUnit plugins.
- Configure pipeline script path as ci/Jenkinsfile.
- Configure ECR_REGISTRY as ACCOUNT_ID.dkr.ecr.REGION.amazonaws.com and AWS_DEFAULT_REGION.
- Add Jenkins credential sonarqube-token and SONAR_HOST_URL to enable SonarQube.
- Set ZAP_TARGET_URL only for an owned, isolated development deployment.
- Set COSIGN_KMS_URI only after configuring a KMS signing key and permissions.

Never store credentials in Git. Prefer IAM roles/OIDC over long-lived AWS keys.

## ArgoCD bootstrap
Install ArgoCD and ensure it can read this repository. Review the ECR image placeholder in kubernetes/overlays/dev/kustomization.yaml. Then bootstrap the root Application:

kubectl apply -n argocd -f gitops/argocd/root-app.yaml

The root app discovers child Applications in gitops/argocd/apps. It manages:
- Kyverno chart 3.10.0
- Trivy Operator chart 0.39.0
- Kubescape Operator chart 1.43.1
- Application workloads and Kyverno audit policies

The Kyverno Application is assigned an earlier sync wave than the policy Application so its CRDs are installed first. Confirm the child Applications are Healthy before expecting policies to appear.

## What is deployed vs run in CI
- Gitleaks, OWASP Dependency-Check, Checkov, Trivy CLI, Syft, Cosign and ZAP run as pipeline tools.
- Kyverno, Trivy Operator and Kubescape are configured as ArgoCD-managed cluster components.
- SonarQube is an external service in this starter: configure SONAR_HOST_URL and the Jenkins credential. Deploying SonarQube itself requires persistent storage and substantial memory; do not enable it on a small Kind VM without sizing.
- DefectDojo is not wired yet; it can be added later as a findings aggregation platform after we decide its storage/database setup.

## Important staged rollout
- Existing app uses legacy Java/Tomcat dependencies. Do not upgrade runtime blindly; validate compatibility first.
- The Tomcat image may run as root. The Deployment does not claim non-root hardening until the container user is verified and a hardened image is built.
- Kyverno policy starts in Audit mode. Review reports before Enforce.
- Dependency-Check uses CVSS threshold 11 as an initial report-only setting for this legacy dependency tree. After triage, set an agreed threshold and remediate findings.
- Trivy HIGH/CRITICAL findings fail the pipeline.
- ZAP is conditional and must target an owned test environment.
- Rotate and restrict the previously exposed Google Maps API key in Google Cloud, then remove it from source. A scanner finding does not revoke a credential.
- Exclude generated Maven target directories from Git and retain scan reports as CI artifacts.

## Production follow-up
Pin scanner image digests, configure ECR immutable tags, automate GitOps updates through reviewed PRs, add Cosign signature verification at admission, and move GitOps manifests to a separate repository when adopting production separation of duties.
