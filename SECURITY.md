# Security Policy

## Scope

Cloud Guardian is an educational cloud-security project.
This policy covers the source code, Terraform infrastructure,
CI/CD workflows, and project documentation.

## Reporting a Vulnerability

Please do not disclose security vulnerabilities in public issues.

Use GitHub's private vulnerability reporting feature if it is enabled
for this repository. Otherwise, contact the repository maintainers
privately through GitHub.

Include:
- A clear description of the issue.
- Steps to reproduce it.
- Potential impact.
- Suggested remediation, if known.

Do not include real credentials, access tokens, private keys,
personal information, or sensitive production data in a report.

## Security Practices

- Never commit AWS credentials, API keys, tokens, or private keys.
- Use least-privilege IAM permissions.
- Review Terraform plans before applying infrastructure changes.
- Require review before merging changes into the main branch.
- Run automated security checks on pull requests.
- Keep dependencies and GitHub Actions updated.
- Do not run destructive infrastructure changes without explicit approval.

## Supported Versions

Only the current development branch is actively maintained.
