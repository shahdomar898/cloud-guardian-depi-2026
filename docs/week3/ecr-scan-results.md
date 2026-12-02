# ECR Image Scan Results — Cloud Guardian (Week 3)

Date: 2026-12-02. No image has been built or pushed yet, so there is no
image scan result to report — and none is invented here. What exists
today is the filesystem scan of the app source and the CI pipeline that
will scan the image.

## 1. Trivy filesystem scan of the app source

- Command (local):
  `trivy fs --scanners vuln,misconfig,secret --severity HIGH,CRITICAL src/app`
  (run as part of the full project scan — see
  `docs/week1/sast-dast-sca-results.md`).
- Trivy version: 0.77.0.
- Result for `src/app/Dockerfile` and the app files: **0 HIGH/CRITICAL
  vulnerabilities, 0 secrets, 0 misconfigurations.**
- What the scan actually covers: the Dockerfile and the four pinned
  dependencies in `requirements.txt` (fastapi, uvicorn, boto3,
  psycopg2-binary). A filesystem scan checks the files on disk; it is
  not the same as scanning the built image, which also includes the
  `python:3.12-slim` base image layers.

## 2. Image scan in CI (not run yet)

The `docker-build` job in `.github/workflows/ci-cd.yml` builds the
image, scans it, and pushes it to ECR only if the scan passes. It runs
on push to `main`, after the `security-checks` job:

```yaml
- name: Build Docker image
  run: |
    docker build -t <registry>/cloud-guardian-depi-2026-dev-app:${{ github.sha }} src/app

- name: Scan image with Trivy
  uses: aquasecurity/trivy-action@master
  with:
    image-ref: <registry>/cloud-guardian-depi-2026-dev-app:${{ github.sha }}
    format: 'table'
    severity: 'CRITICAL,HIGH'
    exit-code: '1'

- name: Push image to ECR
  run: |
    docker push <registry>/cloud-guardian-depi-2026-dev-app:${{ github.sha }}
```

`exit-code: 1` means any HIGH or CRITICAL finding fails the job and the
image is never pushed. The image tag is the commit SHA.

## 3. ECR repository settings

From `ecr.tf` (`aws_ecr_repository.app`):

| Setting | Value | Why |
|---|---|---|
| Scan on push | `true` | Every pushed image is scanned by ECR automatically, in addition to the Trivy scan in CI. |
| Image tag mutability | `IMMUTABLE` | A pushed tag cannot be overwritten, so the image ECS runs is the image that was scanned. |
| Encryption | KMS, project key | Images at rest are encrypted with `aws_kms_key.main`. |
| Repository name | `cloud-guardian-depi-2026-dev-app` | Matches `ECR_REPOSITORY` in the CI workflow. |

## 4. Dockerfile hardening (already in place)

From `src/app/Dockerfile`:

- Multi-stage build: dependencies are installed in a builder stage,
  the final image holds only the app code.
- Base image `python:3.12-slim` (no full Debian, smaller surface).
- Runs as non-root user `appuser`.
- Listens on port 8080, matching `container_app_port`.

## 5. What to do after the first push

1. Let CI build, scan and push the image (or build and push manually
   — see `docs/run-order.md`, step 5).
2. Read the Trivy table output in the Actions log and record the real
   counts in this file.
3. Check the ECR console: the scan-on-push result for the pushed tag.
4. Put the pushed image URI in `terraform.tfvars` as
   `container_image` and apply again so ECS runs it.
