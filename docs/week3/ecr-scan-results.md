# ECR Image Scan Results — Cloud Guardian (Week 3)

Date: 2026-12-02. A local image was built and scanned; no image has been
pushed to ECR yet. The final image scan reported zero CRITICAL/HIGH
vulnerabilities after refreshing Debian security packages in the runtime
image. The initial scan found a fixable `libzstd1` HIGH advisory
(`CVE-2026-124851`), which the runtime package upgrade resolved.

## 1. Trivy filesystem scan of the app source

- Command (local):
  `trivy fs --scanners vuln,misconfig,secret --severity HIGH,CRITICAL --ignore-unfixed src/app`
  (run as part of the full project scan — see
  `docs/week1/sast-dast-sca-results.md`).
- Trivy version: 0.77.0.
- Result: **0 HIGH/CRITICAL dependency vulnerabilities and 0 Dockerfile
  misconfigurations**; `pip-audit` also reported no known vulnerabilities in
  `requirements-dev.txt`.
- What the scan actually covers: the Dockerfile and the four pinned
  dependencies in `requirements.txt` (fastapi, uvicorn, boto3,
  psycopg2-binary). A filesystem scan checks the files on disk; it is
  not the same as scanning the built image, which also includes the
  `python:3.12.16-slim-trixie` base image layers.

## 2. Image scan in CI (not run in GitHub yet)

The workflow runs Terraform plan and unit tests, bootstraps the ECR
repository, then builds and scans the image. Only a passing scan allows the
image push; the full Terraform apply waits for that push:

The scan gate uses severity `CRITICAL,HIGH`, `ignore-unfixed: true`, and
`exit-code: '1'`. The image is tagged with the commit SHA plus workflow run
and attempt IDs, then passed to Terraform after the push.

## 3. ECR repository settings

From `ecr.tf` (`aws_ecr_repository.app`):

| Setting | Value | Why |
|---|---|---|
| Scan on push | `true` | Every pushed image is scanned by ECR automatically, in addition to the Trivy scan in CI. |
| Image tag mutability | `IMMUTABLE` | A pushed tag cannot be overwritten, so the image ECS runs is the image that was scanned. |
| Encryption | KMS, project key | Images at rest are encrypted with `aws_kms_key.main`. |
| Repository name | `cloud-guardian-depi-2026-dev-app` | Matches the default Terraform project/environment name and is read from the Terraform output by CI. |

## 4. Dockerfile hardening (already in place)

From `src/app/Dockerfile`:

- Multi-stage build: dependencies are installed in a builder stage,
  the final image holds runtime packages and app code.
- Base image `python:3.12.16-slim-trixie` (patched Python/Debian slim image).
- Runs as non-root user `appuser`.
- Listens on port 8080, matching `container_app_port`.

## 5. What to do after the first push

1. Let CI bootstrap ECR, build, scan and push the image before the full
   Terraform apply (or do the same manually — see `docs/run-order.md`).
2. Read the Trivy table output in the Actions log and record the real
   counts in this file.
3. Check the ECR console: the scan-on-push result for the pushed tag.
4. Confirm the full Terraform apply uses the pushed image URI so ECS runs
   the scanned image.
