# Independent acceptance and grading checklist

QA performed on 18 December 2026 on the live Ubuntu 24.04.5 LTS WSL2 instance.
The command transcript is [08-qa.txt](evidence/08-qa.txt). Earlier phase evidence
is linked below. The independent checks record the state before tagging. Final release verification is recorded below.

## Assignment requirements

| Requirement | Result | Evidence and implementation |
| --- | --- | --- |
| 1. Server directory layout, service user and permissions | Pass | [Deployment evidence](evidence/01-deployment.txt) records `getent passwd appsvc` and `ls -ld` / `ls -l` output for application, venv, settings, log and TLS paths. [Architecture](architecture.md) explains ownership. [Setup script](../scripts/setup.sh) recreates them. |
| 1. Required packages | Pass | [Preflight](evidence/00-preflight.txt), [deployment](evidence/01-deployment.txt), [work log](WORKLOG.md), and successful repeat installation in [automation evidence](evidence/05-automation.txt). Package and application dependencies are in [setup.sh](../scripts/setup.sh) and [requirements.txt](../app/requirements.txt). |
| 2. Managed background process with dedicated service user | Pass | [systemd unit](../configs/devopsapp.service) uses appsvc, `Restart=on-failure`, NoNewPrivileges, ProtectSystem, ProtectHome, PrivateTmp and EnvironmentFile. [QA](evidence/08-qa.txt) shows the service enabled and active after restart. |
| 2. Flask routes, Gunicorn and configurable settings | Pass | [app.py](../app/app.py), [app.conf](../configs/app.conf) and [environment template](../configs/app.env.example). [QA](evidence/08-qa.txt) confirms JSON root and health responses, with Gunicorn on 127.0.0.1:8000. |
| 2. nginx reverse proxy and self-signed HTTPS | Pass | [nginx configuration](../configs/nginx-devopsapp.conf). [QA](evidence/08-qa.txt) shows nginx syntax validation, successful nginx restart, HTTP 301 to HTTPS and TLS certificate-verified HTTP 200. |
| 3. SSH key login, disabled passwords and root login | Pass | [SSH configuration](../configs/sshd-hardening.conf), [security procedure](security.md), [security evidence](evidence/02-security.txt). The initial separate key-only login preceded configuration validation and reload. Independent [QA](evidence/08-qa.txt) verifies `sshd -t`, effective policy and a successful key-only login during setup. |
| 3. Firewall only allows TCP 22, 80 and 443 inbound | Pass | [Security evidence](evidence/02-security.txt); [QA](evidence/08-qa.txt) shows UFW active, default deny incoming / allow outgoing and only these three explicit IPv4 and IPv6 inbound rules. |
| 3. Verify curl, ss, ping and dig | Pass | [Deployment evidence](evidence/01-deployment.txt), [security evidence](evidence/02-security.txt) and [QA](evidence/08-qa.txt) contain real command results. |
| 3. Deliberately stop app, diagnose and recover | Pass | [Troubleshooting](troubleshooting.md), [service fault evidence](evidence/03-service-fault.txt). nginx 502, absent listener, direct connection failure and recovery are documented. |
| 3. Block port, diagnose and restore | Pass | [Troubleshooting](troubleshooting.md), [port fault evidence](evidence/04-port-fault.txt). A temporary localhost HTTPS reject rule generated a connection failure with both services still active. [QA](evidence/08-qa.txt) confirms the rule is absent and TLS health returns HTTP 200. |
| 4. Monitor disk, memory, CPU and /health | Pass | [healthcheck.sh](../scripts/healthcheck.sh), [monitoring guide](monitoring.md), [monitoring evidence](evidence/03-monitoring.txt) and [QA](evidence/08-qa.txt). |
| 4. Timestamped log, adjustable WARN/CRIT, input validation, timeout, meaningful exits | Pass | [healthcheck.sh](../scripts/healthcheck.sh) checks exact HTTP 200 and JSON status, validates thresholds and arguments, samples CPU and writes ISO 8601 timestamps. [Monitoring evidence](evidence/03-monitoring.txt) proves healthy, warning, critical, invalid input and real app outage outcomes. |
| 4. Scheduled monitor and ShellCheck | Pass | [Monitor service](../configs/devopsapp-monitor.service) and [timer](../configs/devopsapp-monitor.timer). [QA](evidence/08-qa.txt) shows active timer, appsvc service identity, exit 0, recent log entries, ShellCheck and Bash syntax success. |
| 4. Idempotent setup and safe SSH changes | Pass on live target | [setup.sh](../scripts/setup.sh) verifies Ubuntu/systemd/root and SSH key authentication, backs up modified configurations, validates services, handles errors, preserves existing settings/certificate and prevents concurrent setup runs. [Automation evidence](evidence/05-automation.txt) contains two successful runs and unchanged certificate fingerprint. [QA](evidence/08-qa.txt) contains a successful independent third run and dry-run. A separate fresh VM was outside the executed test scope. |
| 5. GitHub repo, meaningful commits, ignore configuration | Pass | [Public repository](https://github.com/AyushC-0/DevOps_Endterm), [.gitignore](../.gitignore), [Git history evidence](evidence/06-git-workflow.txt). [QA](evidence/08-qa.txt) recorded 21 reachable commits before QA and a clean tracked-file private-key/token marker scan. |
| 5. Separate feature branches and real merged PRs | Pass | [Monitoring PR #1](https://github.com/AyushC-0/DevOps_Endterm/pull/1), [security hardening PR #2](https://github.com/AyushC-0/DevOps_Endterm/pull/2). [QA](evidence/08-qa.txt) queried GitHub and confirmed both MERGED. |
| 5. Planned real merge conflict and manual resolution | Pass | [Merge conflict narrative](merge-conflict.md) contains merge failure, UU status, actual markers, combined resolution and commit f43c89e. |
| 5. Annotated v1.0 tag and GitHub Release | Pass | [Release v1.0](https://github.com/AyushC-0/DevOps_Endterm/releases/tag/v1.0) and [release evidence](evidence/09-release.txt) confirm the remote annotated tag, published release and matching PDF SHA-256. |
| A. README / scripts / configs / docs | Pass | [README](../README.md), tracked [scripts](../scripts/), [configs](../configs/), [documentation](./) and [work log](WORKLOG.md). |
| B. Four to six page PDF plus editable source | Pass | [Report PDF](report.pdf), [Markdown source](report.md), [CSS](report.css), and [PDF metadata](evidence/07-report.txt). Independent `pdfinfo` in [QA](evidence/08-qa.txt) confirms six A4 pages. |
| B. Diagram, request lifecycle, real command outputs and fault write-up | Pass | [Rendered architecture](architecture.svg), [diagram source](architecture.dot), [Mermaid and ASCII diagrams](architecture.md), [request journey](request-lifecycle.md), [report](report.pdf), and [troubleshooting](troubleshooting.md). |

## Grading row cross-reference

| Grading row | Weight | Review references |
| --- | ---: | --- |
| Server setup and deployment | 8 | [Deployment evidence](evidence/01-deployment.txt), [service unit](../configs/devopsapp.service), [nginx](../configs/nginx-devopsapp.conf), [QA restart and endpoint verification](evidence/08-qa.txt) |
| Networking and security | 7 | [Security procedure](security.md), [security evidence](evidence/02-security.txt), [two fault experiments](troubleshooting.md), [effective SSH and UFW in QA](evidence/08-qa.txt) |
| Automation and scripting | 10 | [setup.sh](../scripts/setup.sh), [healthcheck.sh](../scripts/healthcheck.sh), [monitoring evidence](evidence/03-monitoring.txt), [two setup runs](evidence/05-automation.txt), [independent setup repeat and ShellCheck](evidence/08-qa.txt) |
| Git workflow | 10 | [Real merged PR #1](https://github.com/AyushC-0/DevOps_Endterm/pull/1), [real merged PR #2](https://github.com/AyushC-0/DevOps_Endterm/pull/2), [manual conflict resolution](merge-conflict.md), [commit graph](evidence/06-git-workflow.txt), final [release](https://github.com/AyushC-0/DevOps_Endterm/releases/tag/v1.0) |
| Documentation and README | 5 | [README](../README.md), [report PDF](report.pdf), [report source](report.md), [diagram](architecture.svg), [request lifecycle](request-lifecycle.md), [work log](WORKLOG.md) |

## Independent QA results

- Restarted Gunicorn and observed a transient 502 while its workers started. The next health check succeeded. Restarted nginx and verified HTTP 301 and HTTPS 200 with the local certificate explicitly trusted.
- Confirmed the app, nginx, SSH and monitor timer are enabled and active. UFW remains active and the temporary reject rule is absent. The monitor ran as appsvc with exit 0 and recorded fresh disk, memory, CPU and health entries.
- Verified effective SSH hardening and both pre- and post-reload key-based login during the independent setup run.
- ShellCheck and Bash syntax checks passed for both scripts. Dry-run and the independent repeat deployment returned 0.
- GitHub reported both PRs merged. The committed PDF has six A4 pages. The tracked-file scan found no private-key headers or GitHub token patterns. After the QA commit, the annotated v1.0 tag and release were published and verified in [release evidence](evidence/09-release.txt).

## Test boundaries

The test environment was Ubuntu 24.04.5 LTS in WSL2 NAT mode with systemd. Linux-local
reachability and TLS were tested; external LAN/public access through Windows was
outside the performed test scope. The nftables backend operated successfully on
this WSL kernel. Other kernels may require iptables-legacy after diagnosis. A
self-signed certificate requires explicit local trust to authenticate the server.
A distinct clean Ubuntu VM was not provisioned. The dry-run and three real
deployment runs on the same host establish the observed repeatability.

After final release verification, the operator should remove the temporary sudo
exception using `sudo rm /etc/sudoers.d/99-codex-temp`.
