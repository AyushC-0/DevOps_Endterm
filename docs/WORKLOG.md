# Work log

## Phase 0

- Initial preflight in the restricted Codex environment could not access systemd, sudo, networking or the project directory for writes. The operator enabled permission escalation, passwordless sudo and GitHub CLI authentication.
- Host preflight then confirmed Ubuntu 24.04.5 LTS, systemd running, sudo working, WSL2 NAT networking, GitHub reachable and an empty public GitHub repository. Existing ED25519 key is registered in GitHub; reuse it.
- nginx, UFW, ShellCheck and Pandoc are initially missing. Ports 80, 443 and 8000 were available; SSH was socket activated.

## Phase 1

- Installed nginx, UFW, Python venv, DNS/network diagnostics, ShellCheck and PDF tools using apt.
- Created appsvc as a non-login system user, installed the Flask application and Gunicorn in an appsvc-owned virtual environment, and installed root-owned configuration.
- Generated a localhost self-signed TLS certificate outside the repository; preserved the package default nginx site symlink by moving it to a timestamped backup.
- Enabled devopsapp.service and nginx. Verified HTTP 301, HTTPS health 200, root endpoint, service status, listeners and directory ownership. See evidence/01-deployment.txt.
- Created isolated worktrees inside .worktrees for feature/monitoring and feature/security-hardening from the verified main branch.
