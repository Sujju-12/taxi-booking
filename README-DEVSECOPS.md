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
9. Push the approved full-commit-SHA image tag to Docker Hub from trusted dev/main branch builds only.
10. Optional Cosign signing.
11. Optional OWASP ZAP baseline DAST against a non-production URL.
12. Publish reports and image tag for a reviewed GitOps update.

Jenkins does not deploy to Kubernetes. ArgoCD reconciles manifests from Git.

## Docker Hub configuration
1. Create a Docker Hub repository named taxi-booking.
2. Set the Jenkins environment variable DOCKERHUB_NAMESPACE to `srujan12` (or your Docker Hub organization if you later move the image).
3. Add a Jenkins Username with password credential with ID dockerhub-credentials. Use a Docker Hub access token as the password, not your account password.
4. The pipeline tags images as DOCKERHUB_NAMESPACE/taxi-booking:<full-commit-sha>. Feature and pull-request builds can build and scan images but cannot push them.
5. Prefer an immutable-tag policy for release tags in Docker Hub.

For a public Docker Hub repository, Kubernetes can pull without credentials. For a private repository, create an imagePullSecret in the taxi-booking namespace and reference it from the Deployment's spec.template.spec.imagePullSecrets. Never commit the secret YAML or token.

## Jenkins prerequisites
- Docker CLI and daemon access.
- Maven 3.9.x and JDK 21 on the Jenkins agent (the Maven compiler configuration targets Java 8 bytecode).
- The runtime image is Tomcat 9.0.125 on Java 17; the application uses the Java EE `javax.*` namespace.
- Jenkins Pipeline, Credentials Binding and JUnit plugins.
- Configure pipeline script path as ci/Jenkinsfile.
- Configure Jenkins global environment variable `DOCKERHUB_NAMESPACE=srujan12`.
- Use a Multibranch Pipeline so `BRANCH_NAME` is populated. Docker Hub publishing and Cosign signing are restricted to `dev` and `main`.
- Add Jenkins credential sonarqube-token and SONAR_HOST_URL to enable SonarQube.
- Set ZAP_TARGET_URL only for an owned, isolated development deployment.
- Set COSIGN_KMS_URI only after configuring a signing key and permissions.

Never store credentials in Git. Use Jenkins Credentials for Docker Hub and SonarQube tokens.

## ArgoCD bootstrap
Install ArgoCD and ensure it can read this repository. The Kind-local overlay is `kubernetes/overlays/kind` and keeps the `taxi-booking:dev` image loaded into the local Kind node. The ArgoCD dev overlay is `kubernetes/overlays/dev` and points to `docker.io/srujan12/taxi-booking`. After a trusted Jenkins build has pushed an image, replace `REPLACE_WITH_COMMIT_SHA` in `kubernetes/overlays/dev/kustomization.yaml` with the exact full commit SHA from the Jenkins `image-tag.txt` artifact. Do not sync the Application while the placeholder remains. Merge the reviewed GitOps change into the `dev` branch because the ArgoCD Application tracks `targetRevision: dev`. Do not sync the workload Application while the placeholder remains. Commit this GitOps image update through a reviewed change, then bootstrap the root Application:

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
- SonarQube is an external service in this starter: configure SONAR_HOST_URL and the Jenkins credential. Deploying SonarQube itself requires persistent storage and substantial memory; size it before installing.
- DefectDojo is not wired yet; it can be added later as a findings aggregation platform.

## Important staged rollout
- Existing app uses legacy Java EE `javax.*` APIs and old dependencies. Tomcat 9 is the compatible supported major line; Tomcat 10+ requires Jakarta namespace migration. The updated image is configured for Tomcat 9.0.125 / Java 17 and UID/GID 10001, but this must pass a clean image build and runtime test before it is considered verified.
- Tomcat 9.0.x reaches end of support on 31 March 2027. Plan and test the Tomcat 9.1 transition when the branch is released.
- Kyverno policy starts in Audit mode. Review reports before Enforce.
- Dependency-Check uses CVSS threshold 11 as an initial report-only setting for this legacy dependency tree. After triage, set an agreed threshold and remediate findings.
- Trivy HIGH/CRITICAL findings fail the pipeline.
- ZAP is conditional and must target an owned test environment. Its report output uses the Jenkins `jenkins_home` named volume so it remains visible to the Jenkins workspace and artifact archiver.
- Rotate and restrict the previously exposed Google Maps API key in Google Cloud, then remove it from source. A scanner finding does not revoke a credential.
- Exclude generated Maven target directories from Git and retain scan reports as CI artifacts. The Docker `.dockerignore` excludes generated files and local secrets while explicitly retaining `taxi-booking/target/taxi-booking-1.0.1.war` for the image build.

## Production follow-up
Pin scanner image digests, configure Docker Hub immutable tags, automate GitOps updates through reviewed PRs, add Cosign signature verification at admission, and move GitOps manifests to a separate repository when adopting production separation of duties.
