# Taxi Booking — DevSecOps & GitOps Portfolio Project

A legacy Java/Maven WAR application modernised with a security-focused container, Kubernetes deployment, Traefik ingress, Jenkins CI security checks, and an ArgoCD-oriented GitOps workflow.

> **Project status:** Local Kind deployment and HTTP ingress have been verified. Some production hardening and CI stages remain follow-up work; see [Known gaps](#known-gaps-and-next-steps). This README distinguishes implemented controls from controls that are only configured or not yet enforced.

## Architecture

```text
Developer
   |
   v
GitHub repository
   |
   v
Jenkins Multibranch Pipeline
   |-- Maven build and unit tests
   |-- Gitleaks / Dependency-Check / Checkov / Trivy
   |-- Container build and image security checks
   |-- SBOM generation / optional image signing
   |
   v
Reviewed GitOps change in Git
   |
   v
ArgoCD (reconciliation owner)
   |
   v
Kubernetes (Kind for local development; EKS target)
   |
   v
Traefik Ingress -> Service -> Taxi Booking Pod
```

Jenkins is intended to build, test, scan and publish images. **ArgoCD owns Kubernetes deployment and drift reconciliation**; Jenkins should not run `kubectl apply` against the workload cluster.

## Repository layout

- `ci/Jenkinsfile` — Jenkins pipeline.
- `kubernetes/base/` — namespace, deployment, service, ingress, Traefik middleware and NetworkPolicy.
- `kubernetes/overlays/kind/` — local Kind overlay using the image loaded into the Kind node.
- `kubernetes/overlays/dev/` — registry-backed overlay consumed by the ArgoCD dev Application.
- `gitops/argocd/` — ArgoCD application configuration.
- `README-DEVSECOPS.md` — additional CI/CD and GitOps setup notes.

## Prerequisites

- Git and Docker Engine.
- kubectl, Kind and Helm.
- A running Jenkins controller with Docker CLI/daemon access and the required pipeline plugins.
- Optional: Docker Hub account and Jenkins credential for image publishing.
- Optional: ArgoCD installed in the target cluster.

The commands below assume the repository is checked out locally and the current branch is `feature/jenkins-scanner-volume-fix`.

## Step-by-step: local Kubernetes deployment

The local Kind workflow uses `kubernetes/overlays/kind`. The ArgoCD-managed dev workflow uses `kubernetes/overlays/dev`; do not sync that overlay until its placeholder image tag has been replaced with a real Jenkins build tag.

### 1. Get the project and select the working branch

```bash
git clone https://github.com/Sujju-12/taxi-booking.git
cd taxi-booking
git switch feature/jenkins-scanner-volume-fix
git pull origin feature/jenkins-scanner-volume-fix
```

### 2. Build the Maven application

```bash
mvn clean package
```

The application WAR is expected at `taxi-booking/target/taxi-booking-1.0.1.war`. Review Maven test output and resolve build or test failures before building the container.

### 3. Build the hardened local image

```bash
docker build -t taxi-booking:dev .
```

The updated Dockerfile uses the versioned Tomcat 9.0.125 / Java 17 image, creates a dedicated UID/GID 10001, copies the WAR with non-root ownership, defines a health check, and disables automatic WAR unpacking/deployment. Tomcat 9 preserves the application's `javax.*` namespace. Rebuild and test this updated image before treating the change as verified. Tomcat 9.0.x support ends on 31 March 2027; plan the move to the Tomcat 9.1 line when available.

### 4. Create or check the Kind cluster

```bash
kind get clusters
kubectl config current-context
kubectl get nodes
```

If the intended local cluster does not exist, create it:

```bash
kind create cluster --name taxi-booking-dev
```

### 5. Load the image into Kind

```bash
kind load docker-image taxi-booking:dev --name taxi-booking-dev
```

For a local image, the Kind overlay uses `imagePullPolicy: IfNotPresent`. The image must be loaded into the Kind node before deployment. The separate ArgoCD dev overlay points to Docker Hub and must be updated with the actual commit tag produced by Jenkins before syncing.

### 6. Install Traefik

The local cluster used Traefik Helm chart 43.4.0 (Traefik v3.8.3) as a NodePort service:

```bash
helm repo add traefik https://traefik.github.io/charts
helm repo update
helm upgrade --install traefik traefik/traefik \
  --namespace traefik --create-namespace \
  --version 43.4.0 \
  --set service.spec.type=NodePort \
  --set ports.web.nodePort=30080 \
  --set ports.websecure.nodePort=30443 \
  --wait --timeout 5m
```

Check the controller and IngressClass:

```bash
kubectl get pods,svc -n traefik
kubectl get ingressclass
```

### 7. Render and inspect the Kind overlay

```bash
kubectl kustomize kubernetes/overlays/kind
kubectl kustomize kubernetes/overlays/kind | grep 'image:'
```

Expected local image reference:

```yaml
image: taxi-booking:dev
```

### 8. Apply the Kubernetes resources

```bash
kubectl apply -k kubernetes/overlays/kind
kubectl rollout status deployment/taxi-booking -n taxi-booking
kubectl get pods,svc,ingress,middleware,networkpolicy -n taxi-booking
```

The Kustomize base contains the Namespace, Deployment, Service, Ingress, two Traefik Middleware resources (security headers and rate limiting), and a NetworkPolicy.

### 9. Test the application through Traefik

In terminal 1, forward Traefik's HTTP service:

```bash
kubectl port-forward -n traefik svc/traefik 8080:80
```

In terminal 2:

```bash
curl -i -H "Host: taxi.local" \
  http://localhost:8080/taxi-booking-1.0.1/
```

The local test returned **HTTP 200 OK**.

### 10. Verify response security headers

```bash
curl -sSI -H "Host: taxi.local" \
  http://localhost:8080/taxi-booking-1.0.1/
```

Verified response headers:

- `Permissions-Policy: camera=(), microphone=(), geolocation=()`
- `Referrer-Policy: strict-origin-when-cross-origin`
- `X-Content-Type-Options: nosniff`
- `X-Frame-Options: DENY`

These headers confirm the Traefik security-headers middleware is active on the tested HTTP route. The rate-limit middleware is configured; perform a controlled request test and inspect Traefik responses/logs to verify its behaviour separately.

## Step-by-step: CI security pipeline

The Jenkins pipeline is designed to run these checks in sequence, subject to each stage's configuration and gating conditions:

1. Checkout source.
2. Maven build and unit tests.
3. Gitleaks secret scanning.
4. OWASP Dependency-Check.
5. SonarQube analysis when configured.
6. Checkov infrastructure/Kubernetes manifest scan.
7. Trivy filesystem and configuration scans.
8. Build container image.
9. Trivy container image scan.
10. Syft SBOM generation.
11. Docker Hub push from permitted trusted branches.
12. Optional Cosign signing.
13. Optional OWASP ZAP baseline scan against an explicitly configured test URL.
14. Publish reports and provide an image tag for the GitOps update.

Configure the Jenkins Multibranch Pipeline Script Path as `ci/Jenkinsfile`. Configure `DOCKERHUB_NAMESPACE=srujan12` and a Jenkins username/password credential with ID `dockerhub-credentials` for Docker Hub publishing. Use a Docker Hub access token as the credential password; never commit it to Git.

**Do not treat a pipeline as fully passed merely because early stages passed.** A failed Checkov stage can skip later Trivy, image publishing, SBOM, signing and GitOps stages. Review the Jenkins stage view and archived reports for the exact build.

## GitOps workflow

1. Jenkins builds and scans the application image.
2. A trusted build publishes an immutable full-commit-SHA image tag to Docker Hub.
3. A reviewed Git change updates the environment overlay to that exact image tag (preferably digest-pinned for production).
4. ArgoCD reads the desired state from Git and reconciles the cluster.
5. Verify ArgoCD Application health and sync status.

Jenkins should not directly apply application manifests. Do not sync an overlay containing a placeholder image tag.

## Known gaps and next steps

These items are **not claimed as completed**:

1. **TLS/HTTPS:** The local Ingress currently serves HTTP. Configure a certificate (for example with cert-manager and a trusted/internal issuer) and add a `tls` section to the Ingress before claiming HTTPS.
2. **NetworkPolicy enforcement:** The NetworkPolicy manifest is present, but the default Kind `kindnet` CNI does not enforce NetworkPolicy. Install and verify a policy-capable CNI such as Calico or Cilium before claiming pod traffic isolation.
3. **Higher non-root UID:** The Dockerfile and Kubernetes Deployment are now configured for UID/GID 10001. Rebuild the image and verify the running process identity, writable mounted directories and application response before marking this control verified.
4. **Image immutability:** Use a real registry image digest or immutable full-commit-SHA tag in non-local overlays. Do not invent or hardcode a digest.
5. **Checkov findings:** Previously observed findings included UID policy, image pull policy, digest pinning and NetworkPolicy enforcement/configuration. Re-run Checkov after changes and document any justified local-development exceptions.
6. **Pipeline completion:** Verify Trivy filesystem/image scans, SBOM generation, image publishing, Cosign signing and GitOps handoff in a complete Jenkins run. Configure required credentials and permissions first.
7. **Dependency remediation:** Review Dependency-Check findings and update legacy dependencies only after validating compatibility with the application's Java/Tomcat runtime.
8. **Credential hygiene:** Rotate/revoke any historical credentials that may still be active. Removing a secret from Git history does not revoke it. Rotate and restrict the previously exposed Google Maps API key in Google Cloud and remove it from source.
9. **Policy and runtime verification:** Test rate limiting, TLS, NetworkPolicy behaviour and container security with observable evidence. A manifest existing in Git is not proof that the runtime enforces it.

## Security principles demonstrated

- Keep secrets out of source control and scan repository history.
- Run application containers as non-root.
- Use read-only root filesystem and drop Linux capabilities where compatible.
- Disable unnecessary service-account token mounting.
- Set CPU and memory requests/limits and health probes.
- Put ingress controls at the cluster edge.
- Separate CI responsibilities from GitOps deployment ownership.
- Treat scanner reports as evidence for remediation, not merely pipeline decoration.

## Local cleanup

Stop the port-forward with Ctrl+C. To remove the local test cluster when it is no longer needed:

```bash
kind delete cluster --name taxi-booking-dev
```

This deletes the local cluster and its workloads; it does not delete the GitHub repository or Docker Hub images.
