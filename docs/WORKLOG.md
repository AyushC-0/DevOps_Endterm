# Work log

## Phase 0

- Initial preflight in the restricted Codex environment could not access systemd, sudo, networking or the project directory for writes. The operator enabled permission escalation, passwordless sudo and GitHub CLI authentication.
- Host preflight then confirmed Ubuntu 24.04.5 LTS, systemd running, sudo working, WSL2 NAT networking, GitHub reachable and an empty public GitHub repository. Existing ED25519 key is registered in GitHub; reuse it.
- nginx, UFW, ShellCheck and Pandoc are initially missing. Ports 80, 443 and 8000 were available; SSH was socket activated.
