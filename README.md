# DevOps Endterm — Flask deployment

A reproducible Ubuntu server deployment of a small Flask application using Gunicorn,
systemd, nginx and TLS. The project demonstrates service management, networking,
security, automation, monitoring and GitHub collaboration.

## Architecture

Client → nginx (80 → 443) → Gunicorn (127.0.0.1:8000) → Flask

![Deployment architecture](docs/architecture.svg)

The root endpoint returns the hostname, application version and environment as JSON.
The /health endpoint returns HTTP 200 with `{"status":"ok"}`. nginx accepts HTTP and
redirects to HTTPS, then proxies HTTPS requests to the loopback-only Gunicorn service.

## Prerequisites

- Ubuntu 24.04 LTS with systemd running, network access and sudo.
- An administrator's existing SSH key and a successful separate localhost key login.
- A fresh VM with ports 22, 80 and 443 available, and no unrelated existing firewall rules.
- Git is needed to obtain the repository.

## Quick start

```bash
git clone https://github.com/AyushC-0/DevOps_Endterm.git
cd DevOps_Endterm
systemctl is-system-running
```

On a fresh VM, prepare an SSH public key for the account that will administer the
server. If the account already has a key, reuse it. Start SSH through systemd and
authorize the public key in that account's authorized_keys. Validate the key login
before hardening.

```bash
sudo apt-get update
sudo apt-get install -y openssh-server
sudo systemctl enable --now ssh
# If you do not already have an SSH key:
ssh-keygen -t ed25519
# Authorize the corresponding public key (only once):
ssh-copy-id -i ~/.ssh/id_ed25519.pub "$USER@localhost"
ssh -o BatchMode=yes -o PasswordAuthentication=no -i ~/.ssh/id_ed25519 "$USER@localhost" true
sudo bash scripts/setup.sh --dry-run --ssh-user "$USER" --ssh-key "$HOME/.ssh/id_ed25519"
sudo bash scripts/setup.sh --ssh-user "$USER" --ssh-key "$HOME/.ssh/id_ed25519"
```

Setup installs the packages, app, TLS certificate, systemd units, monitoring and
security configuration. It verifies SSH key authentication, validates configs and
preserves existing application settings and certificates on repeat runs. Run it
again after changes to deploy the repository's code and managed unit files. If a
custom upstream port is required, update both the app environment and the nginx
upstream consistently.

## Operations

```bash
curl -i http://localhost/
curl -k https://localhost/
curl -ki https://localhost/health
sudo systemctl status devopsapp nginx ssh --no-pager
sudo ss -tlnp
sudo ufw status verbose
sudo sshd -T | grep -Ei 'passwordauthentication|permitrootlogin|authenticationmethods'
sudo systemctl restart devopsapp
sudo journalctl -u devopsapp -n 30 --no-pager
sudo /opt/devopsapp/app/healthcheck.sh --help
sudo systemctl list-timers devopsapp-monitor.timer
sudo tail /var/log/devopsapp/monitor.log
```

For a local self-signed certificate, `curl -k` is a diagnostic shortcut. To verify the
certificate itself, use `sudo curl --cacert /etc/nginx/devopsapp-tls/devopsapp.crt https://localhost/health`.
The production equivalent should use a certificate trusted by intended clients.

## Repository structure

| Path | Purpose |
| --- | --- |
| app/ | Flask application and dependencies |
| configs/ | app settings, nginx, SSH and systemd templates |
| scripts/setup.sh | repeatable server provisioning |
| scripts/healthcheck.sh | disk, memory, CPU and app availability checks |
| docs/ | architecture, request lifecycle, tests, troubleshooting, report and workflow |
| docs/evidence/ | captured command outputs |
| .gitignore | excludes local secrets, logs and worktrees |

## Troubleshooting and verification

- [Architecture and permissions](docs/architecture.md)
- [HTTP request lifecycle](docs/request-lifecycle.md)
- [SSH and firewall guide](docs/security.md)
- [Monitoring guide](docs/monitoring.md)
- [Deliberate outages and recovery](docs/troubleshooting.md)
- [Merge conflict and resolution](docs/merge-conflict.md)
- [Grading checklist](docs/CHECKLIST.md)
- [Project report (PDF)](docs/report.pdf)
- [Work log](docs/WORKLOG.md)

## WSL notes

The live run used WSL2 NAT and systemd. For a WSL installation without systemd,
enable it using the [Microsoft WSL configuration instructions](https://learn.microsoft.com/windows/wsl/wsl-config)
and restart WSL. The default [WSL networking mode](https://learn.microsoft.com/windows/wsl/networking)
supports localhost forwarding to Windows. LAN/public access depends on host and VM
network configuration. Windows networking and firewall settings were left under the
operator's control. UFW uses the Linux netfilter backend, which may require
iptables-legacy on some WSL kernels. Use the backend actually supported by the VM
and keep the three allowed inbound ports. The script is designed for clean Ubuntu with systemd. The non-mutating dry-run and two full repeated setup runs passed on the deployed WSL host. A separate clean VM was not created. See [automation evidence](docs/evidence/05-automation.txt).
