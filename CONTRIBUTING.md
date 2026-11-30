# Contributing to Cloud Guardian

Thank you for contributing to Cloud Guardian.

## Branching

- `main` is the protected integration branch.
- Create a feature branch for every change.
- Use descriptive names, for example:
  `feature/week-1-secure-sdlc`
  `fix/terraform-security-group`
  `docs/update-architecture`

## Development Workflow

1. Pull the latest changes from `main`.
2. Create or switch to a feature branch.
3. Make a focused change.
4. Run the relevant formatting, validation, and security checks.
5. Review the complete diff.
6. Push the branch and open a Pull Request.
7. Merge only after required checks and reviews pass.

## Terraform Rules

- Never commit Terraform state files.
- Never commit credentials or secret values.
- Use variables for environment-specific configuration.
- Prefer least-privilege IAM permissions.
- Run `terraform fmt` and `terraform validate`.
- Review `terraform plan` before any apply.
- Do not apply changes to shared AWS infrastructure without approval.
- Do not create duplicate Terraform states for the same infrastructure.

## Security Rules

- Do not hardcode secrets.
- Do not disable security checks just to make a pipeline pass.
- Explain security-related exceptions in the Pull Request.
- Avoid broad ingress rules and wildcard IAM permissions.
- Do not expose internal infrastructure identifiers unnecessarily.

## Pull Requests

Every Pull Request should explain:

- What changed and why.
- Which project component is affected.
- Whether Terraform resources are added, modified, or removed.
- What tests and security checks were performed.
- Any expected AWS cost or operational impact.

## Commit Messages

Use clear messages, for example:

- `feat: add secure SDLC documentation`
- `ci: add Terraform security workflow`
- `fix: restrict IAM permissions`
- `docs: update deployment instructions`
