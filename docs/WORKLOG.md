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

## Phase 2

- Parallel agents implemented security, monitoring, and automation. The initial SSH config inspection failed because /run/sshd did not exist; starting ssh.service through systemd fixed it. The existing ED25519 key was authorized locally and a separate key-only session succeeded before any password authentication change.
- SSH config validation and key login succeeded after the hardening reload. UFW activated with the nftables backend; its only inbound allow rules are 22, 80 and 443 TCP for IPv4 and IPv6. Key login succeeded again after enabling UFW.
- Deliberate application stop produced nginx 502, no upstream listener and a direct curl connection failure; restart restored HTTPS. The temporary loopback HTTPS reject rule was removed after its counter confirmed the fault; HTTPS and UFW recovered.
- Monitoring passed healthy, WARN, CRIT, invalid-input and real app-outage cases, with a running systemd timer. Both Bash scripts passed ShellCheck.
- Monitoring PR #1 merged. Security PR #2 initially conflicted on the same README Operations line. Combined both changes manually, committed and pushed the resolution. GitHub first returned a stale-base merge error; checking the PR's current mergeability and retrying succeeded.
- setup.sh dry-run and two real setup executions returned 0. Existing settings and TLS certificate were preserved (fingerprint identical); SSH post-reload login, UFW policy and all services remained healthy. Separate clean VM provisioning was not performed.

## Phase 3

- Report Agent authored report.md and report.css, then rendered with Pandoc and WeasyPrint using the Graphviz architecture diagram.
- The first render was eight pages. Adjusted layout and figure size and re-rendered. PDFinfo verified six A4 pages; pdftotext verified all six sections.

## Phase 4

- Independent reviewer restarted Gunicorn and nginx, verified recovery and certificate-verified HTTPS, UFW exact inbound rules, SSH effective key-only policy, monitor timer and appsvc execution.
- ShellCheck and Bash syntax passed for both scripts. Independent dry-run and third live setup run passed; the separate SSH key connection succeeded and all four services were enabled and active.
- Confirmed both feature PRs were merged, the commit count exceeded the requirement, the deliberate rejection rule was absent, and the tracked-file private-key/token marker scan was clean.
- Completed the requirement and grading cross-reference in CHECKLIST.md. See evidence/08-qa.txt for independent command outputs.

- Published annotated tag v1.0 and GitHub Release with report.pdf. Verified the remote tag, non-draft release and PDF asset; the public download's SHA-256 matched the local PDF. The release evidence is recorded on main after the tagged QA snapshot.

## Report revision for submission

- Simplified the report's typography and prose, retaining the architecture, real command outputs, network explanation, troubleshooting and Git workflow.
- Captured five actual XTerm screenshots in an isolated X11 display on the WSL host. The deployment, security, monitoring and Git commands were run again for the captures; the fault screenshot displays selected original recorded transcripts without repeating the outages.
- Generated the revised six-page PDF and checked all pages visually, plus its five embedded raster screenshot images using pdfimages. See evidence/10-report-revision.txt. The original v1.0 release PDF remains the tagged snapshot; the revised report and its sources are on main.
