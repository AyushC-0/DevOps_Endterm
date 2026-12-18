---
title: "DevOps Endterm"
author: "AyushC-0"
date: "18 December 2026"
---

<!-- Rebuild from the repository's docs directory:
     pandoc report.md --standalone --css=report.css --metadata lang=en -t html5 |
       weasyprint --base-url . - report.pdf
     pdfinfo report.pdf
-->

**Server deployment, networking, security, monitoring and automation**

Repository: [AyushC-0/DevOps_Endterm](https://github.com/AyushC-0/DevOps_Endterm)  
System under test: Ubuntu 24.04.5 LTS, WSL2, NAT networking, systemd

## Objective and architecture

Deploy a minimal Flask application under an unprivileged service account, expose it through nginx with HTTPS, secure administration and network ingress, monitor resource utilization and endpoint health, and record a reproducible workflow in Git. All output excerpts in this report came from the live WSL host. Full transcripts are available in `docs/evidence/`.

![Figure 1. Deployment architecture. nginx terminates TLS and connects to the loopback-only Gunicorn listener. systemd manages the application and timer.](architecture.svg)

## Host preparation

Preflight confirmed the Ubuntu release, systemd and the WSL networking mode. nginx, UFW and other missing dependencies were installed with Ubuntu packages. Flask and Gunicorn were installed in an application-specific Python virtual environment.

```text
Description:    Ubuntu 24.04.5 LTS
PID 1: systemd
running
Passwordless sudo check passed
WSL networking mode: nat
```

Source: `docs/evidence/00-preflight.txt` (selected preflight lines).

The app exposes `/` for hostname, version and environment and `/health` for a JSON health response. nginx serves both routes. Gunicorn listens only on `127.0.0.1:8000` with two worker processes. The service and firewall configuration are tracked in `configs/`; the application and dependency manifest are in `app/`.

<div class="page-break"></div>

# 1. Server deployment and request flow

## Service identity and permissions

`devopsapp.service` runs under the non-login user `appsvc`. It uses a dedicated working directory and `EnvironmentFile=/etc/devopsapp/app.env`. Flask reads the configured `app.conf` for version and environment. The unit uses `Restart=on-failure`, `NoNewPrivileges=true`, `ProtectSystem=strict`, `ProtectHome=true` and `PrivateTmp=true`.

Selected real output from `docs/evidence/01-deployment.txt`:

```text
$ getent passwd appsvc
appsvc:x:999:989::/opt/devopsapp:/usr/sbin/nologin
$ sudo ls -ld /opt/devopsapp /opt/devopsapp/{app,venv} /etc/devopsapp /var/log/devopsapp /etc/nginx/devopsapp-tls
drwxr-x--- 2 root   appsvc 4096 Dec 18 19:04 /etc/devopsapp
drwx------ 2 root   root   4096 Dec 18 19:04 /etc/nginx/devopsapp-tls
drwxr-x--- 4 root   appsvc 4096 Dec 18 19:03 /opt/devopsapp
drwxr-x--- 2 root   appsvc 4096 Dec 18 19:03 /opt/devopsapp/app
drwxr-x--- 5 appsvc appsvc 4096 Dec 18 19:03 /opt/devopsapp/venv
drwxr-x--- 2 root   appsvc 4096 Dec 18 19:03 /var/log/devopsapp
```

Root owns app code and configuration (0640); appsvc can read them. The virtual environment is appsvc-owned. The TLS private key is root-owned with mode 0600. nginx uses a self-signed localhost certificate and accepts TLS 1.2/1.3.

```text
$ systemctl status devopsapp.service nginx --no-pager
● devopsapp.service - DevOps Endterm Flask application
     Active: active (running) since Fri 2026-12-18 19:04:06 IST; 2s ago
● nginx.service - A high performance web server and a reverse proxy server
     Active: active (running) since Fri 2026-12-18 19:03:06 IST; 1min 2s ago
$ curl -i http://localhost/
HTTP/1.1 301 Moved Permanently
Location: https://localhost/
$ curl -ki https://localhost/health
HTTP/1.1 200 OK
{"status":"ok"}
$ curl -ksS https://localhost/
{"environment":"production","hostname":"NEO","version":"1.0"}
```

## How one HTTP request travels to Flask

1. **DNS and name resolution (application layer).** The client resolves a hostname to an IP address. localhost resolves on the local host. A real domain uses DNS, typically port 53.
2. **IP and routing (network layer).** IP packets travel to the destination; for localhost, they stay on the loopback interface. Ethernet or Wi-Fi carries frames at the data-link/physical layers for remote clients.
3. **TCP (transport layer).** A SYN, SYN-ACK and ACK establish a connection to port 80 or 443. Port 80 replies with 301 to HTTPS. On 443 the TLS handshake negotiates encryption and validates the server identity when trust is configured.
4. **HTTP (application layer).** nginx decrypts the request and proxies it over a separate TCP connection to `127.0.0.1:8000`, sending HTTP and forwarding headers. A Gunicorn worker passes the request to Flask, which returns status and JSON. nginx encrypts the response for the client.

<div class="page-break"></div>

# 2. Security and network verification

## SSH hardening

OpenSSH was started via systemd. A separate localhost connection using the existing Ed25519 identity and public-key-only authentication succeeded before configuration changed. The configuration was backed up, validated, reloaded and key login re-tested. A successful connection after enabling UFW confirmed continued access.

Selected evidence from `docs/evidence/02-security.txt`:

```text
$ sudo systemctl enable --now ssh.service
active
$ ssh (BatchMode, strict host verification, publickey only) localhost whoami
atopc
$ sudo sshd -t
Configuration validation passed
$ sudo systemctl reload ssh.service
$ ssh (BatchMode, strict host verification, publickey only) localhost whoami
atopc
```

Effective settings after the reload:

```text
port 22
permitrootlogin no
pubkeyauthentication yes
passwordauthentication no
kbdinteractiveauthentication no
authenticationmethods publickey
```

## Firewall and connectivity

UFW defaults to deny incoming traffic and allow outgoing traffic. Inbound exceptions are SSH, HTTP and HTTPS over TCP. The Ubuntu nftables backend worked on this WSL host.

```text
$ sudo ufw status verbose
Status: active
Logging: on (low)
Default: deny (incoming), allow (outgoing), disabled (routed)
To                         Action      From
22/tcp                     ALLOW IN    Anywhere
80/tcp                     ALLOW IN    Anywhere
443/tcp                    ALLOW IN    Anywhere
22/tcp (v6)                ALLOW IN    Anywhere (v6)
80/tcp (v6)                ALLOW IN    Anywhere (v6)
443/tcp (v6)               ALLOW IN    Anywhere (v6)
$ sudo iptables -V
iptables v1.8.10 (nf_tables)
```

The listener evidence from `ss` confirms ports 22, 80 and 443 accept connections on all IPv4 and IPv6 interfaces. The application is restricted to the IPv4 loopback socket, which is reachable only locally. The following tests demonstrate network-layer reachability and name resolution.

```text
$ ping -c 2 -W 3 localhost
2 packets transmitted, 2 received, 0% packet loss, time 1004ms
$ dig +noall +answer localhost
localhost.       1200    IN      A       127.0.0.1
$ dig +noall +answer example.com
example.com.     300     IN      A       104.20.23.154
example.com.     300     IN      A       172.66.147.243
$ curl -ksS --max-time 5 https://localhost/health
{"status":"ok"}
```

<div class="page-break"></div>

# 3. Troubleshooting experiments

Both controlled faults were reverted. The diagnostic process checked the listener, service status, application response, and relevant logs before making a targeted recovery.

## Experiment A — stopped application: HTTP 502

Stopping Gunicorn left nginx running, so nginx responded but could not reach the upstream application. Selected output from `docs/evidence/03-service-fault.txt`:

```text
$ sudo systemctl stop devopsapp.service
$ curl -ki --max-time 5 https://localhost/health
HTTP/1.1 502 Bad Gateway
$ systemctl status devopsapp.service --no-pager -n 5
     Active: inactive (dead) since Fri 2026-12-18 19:11:57 IST; 59ms ago
$ sudo journalctl -u devopsapp.service -n 10 --no-pager
Dec 18 19:11:57 NEO systemd[1]: devopsapp.service: Deactivated successfully.
$ sudo ss -ltnp "( sport = :8000 )"
State Recv-Q Send-Q Local Address:Port Peer Address:PortProcess
$ curl -sS --max-time 3 http://127.0.0.1:8000/health
curl: (7) Failed to connect to 127.0.0.1 port 8000 after 0 ms: Couldn't connect to server
curl exit=7
```

The nginx error log reported `connect() failed (111: Connection refused) while connecting to upstream`. With no listener on port 8000, the cause was isolated to the stopped app service. Starting it restored the upstream. One brief 502 occurred during startup, then retries succeeded.

```text
$ sudo systemctl start devopsapp.service
$ curl -ki --max-time 5 https://localhost/health (retry until ready)
HTTP/1.1 200 OK
{"status":"ok"}
$ systemctl is-active devopsapp.service
active
```

## Experiment B — blocked HTTPS port: TCP rejection

An isolated temporary IPv4 OUTPUT rule rejected TCP traffic to localhost port 443. The request failed before reaching nginx, while the services and direct upstream stayed healthy. Selected output from `docs/evidence/04-port-fault.txt`:

```text
$ sudo iptables -I OUTPUT 1 -p tcp -d 127.0.0.1 --dport 443 -m comment --comment devopsapp-demo-reject -j REJECT --reject-with tcp-reset
$ curl -4ksS --max-time 3 https://localhost/health
curl: (7) Failed to connect to localhost port 443 after 2 ms: Couldn't connect to server
curl exit=7
$ systemctl is-active nginx devopsapp
active
active
$ curl -sS --max-time 3 http://127.0.0.1:8000/health
{"status":"ok"}
```

The temporary rule's counter was one packet (60 bytes). The exact rule was removed with `iptables -D OUTPUT` using the same match and rejection options. Recovery:

```text
$ curl -4fki --max-time 5 https://localhost/health
HTTP/1.1 200 OK
{"status":"ok"}
$ sudo iptables -C OUTPUT (temporary rule)
Temporary rule no longer present
$ sudo ufw status
Status: active
```

Compared with the 502, the healthy upstream and matching rule counter confirmed the network-layer cause. The restrictive UFW policy stayed active. Full commands and diagnosis are in `docs/troubleshooting.md`.

<div class="page-break"></div>

# 4. Automation and monitoring

## Health checks

`scripts/healthcheck.sh` uses strict Bash settings, dependency and threshold validation, timestamped logs and bounded curl timeouts. It samples disk by filesystem, memory by MemAvailable, CPU by interval deltas in `/proc/stat`, and requires HTTP 200 plus JSON status `ok`. WARN and CRIT thresholds default to 80% and 90%. Exit codes are 0 healthy, 1 warning, 2 critical, 64 invalid input and 74 execution/log failure.

`devopsapp-monitor.timer` triggers the unprivileged monitoring service 30 seconds after boot and every 60 seconds thereafter. Logs are written to `/var/log/devopsapp/monitor.log`, owned by appsvc with mode 0640.

Real excerpts from `docs/evidence/03-monitoring.txt`:

```text
$ sudo -u appsvc /opt/devopsapp/app/healthcheck.sh
2026-12-18T19:11:39+05:30 [INFO] disk=2%
2026-12-18T19:11:39+05:30 [INFO] memory=19%
2026-12-18T19:11:40+05:30 [INFO] cpu=4%
2026-12-18T19:11:40+05:30 [INFO] health=ok (HTTP 200, JSON status ok)
2026-12-18T19:11:40+05:30 [INFO] overall=healthy
exit=0
$ sudo -u appsvc env WARN_THRESHOLD=1 CRIT_THRESHOLD=100 /opt/devopsapp/app/healthcheck.sh
2026-12-18T19:11:41+05:30 [WARN] overall=warning
exit=1
$ WARN_THRESHOLD=95 CRIT_THRESHOLD=90 scripts/healthcheck.sh
healthcheck: thresholds must satisfy 1 <= WARN < CRIT <= 100
exit=64
```

With Gunicorn stopped, the monitor returned a critical failure. After restarting Gunicorn the monitor returned healthy again.

```text
2026-12-18T19:12:21+05:30 [CRIT] health check failed (HTTP 502 or invalid JSON status)
2026-12-18T19:12:21+05:30 [CRIT] overall=critical
exit=2
2026-12-18T19:12:23+05:30 [INFO] overall=healthy
exit=0
```

## Reproducible provisioning

`scripts/setup.sh` verifies root, Ubuntu, systemd and the operator's SSH identity. It installs missing dependencies, creates paths and the service user, preserves settings and TLS material, backs up modified files, validates nginx and SSH, provisions UFW and enables monitoring. A lock prevents concurrent setup runs. The dry-run and two live reruns passed. Excerpts from `docs/evidence/05-automation.txt`:

```text
$ shellcheck scripts/setup.sh scripts/healthcheck.sh
ShellCheck exit: 0
Dry-run exit: 0
=== Setup run 1 ===
$ sudo scripts/setup.sh --ssh-user atopc --ssh-key /home/atopc/.ssh/id_ed25519
Setup exit: 0
=== Setup run 2 ===
$ sudo scripts/setup.sh --ssh-user atopc --ssh-key /home/atopc/.ssh/id_ed25519
Setup exit: 0
$ systemctl is-active devopsapp nginx ssh devopsapp-monitor.timer
active
active
active
active
```

The TLS certificate fingerprint before setup and after each run was identical, demonstrating certificate preservation. The same settings, service names and firewall rules persisted. A clean VM was not separately provisioned.

<div class="page-break"></div>

# 5. Git workflow and project delivery

The local project and public GitHub repository track all automation, application sources, configuration, documentation and command evidence. The feature branches were developed in isolated worktrees and merged via real pull requests.

| Feature branch | PR | Result |
|:---|:---|:---|
| feature/monitoring | [#1](https://github.com/AyushC-0/DevOps_Endterm/pull/1) | MERGED |
| feature/security-hardening | [#2](https://github.com/AyushC-0/DevOps_Endterm/pull/2) | MERGED |

At the recorded Git-workflow snapshot the history contained 19 commits, exceeding the eight-commit requirement. Selected retained lines from `git log --oneline --graph --decorate --all` and count (evidence `06-git-workflow.txt`):

```text
*   c2a7743 (HEAD -> main, origin/main) Merge pull request #2 from AyushC-0/feature/security-hardening
|\
| *   f43c89e (origin/feature/security-hardening, feature/security-hardening) fix: resolve README security and monitoring merge conflict
| |\
| |/
|/|
* |   238291d Merge pull request #1 from AyushC-0/feature/monitoring
$ git rev-list --count HEAD
19
```

## Real merge conflict

Both branches edited the same README Operations line. After merging monitoring, the security worktree attempted to merge origin/main. Selected output from `docs/merge-conflict.md`:

```text
$ git merge origin/main
Auto-merging README.md
CONFLICT (content): Merge conflict in README.md
Automatic merge failed; fix conflicts and then commit the result.
git merge exit: 1
$ git status --short
UU README.md
<<<<<<< HEAD
Use key-only SSH for administration and maintain the restricted UFW inbound policy.
=======
Monitor resource thresholds and the HTTPS health endpoint with the scheduled healthcheck.
>>>>>>> origin/main
```

Both requirements were retained by combining the sentences, staging README and confirming there were no unmerged paths. Commit f43c89e records the manual resolution. PR #2 then merged. Release tagging occurs after final QA, with target [v1.0](https://github.com/AyushC-0/DevOps_Endterm/releases/tag/v1.0).

## WSL limitations and reproduction

- WSL2 was in NAT mode. The Linux localhost path and application services were verified. LAN and public access through Windows were outside the test scope.
- nftables worked with UFW. Other WSL kernels may require iptables-legacy after diagnosing netfilter compatibility. systemd must be enabled.
- The local self-signed TLS certificate requires explicit trust for identity verification. The `curl -k` command is used for the localhost demonstration. For production, use a publicly trusted certificate.
- The setup script passed a dry-run and two live reruns on the existing WSL host. It targets systemd-enabled Ubuntu with an authorized SSH key and ports available. A separate fresh Ubuntu VM was not tested.

Repository paths: `README.md` for setup and operation, `docs/troubleshooting.md` for fault diagnosis, `docs/evidence/` for transcripts, and `docs/WORKLOG.md` for the chronological record.
