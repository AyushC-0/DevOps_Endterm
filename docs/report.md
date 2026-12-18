---
title: "DevOps Endterm Project"
author: "AyushC-0"
date: "18 December 2026"
---

<!-- Generate this report from the docs directory:
     pandoc report.md --standalone --css=report.css --metadata lang=en -t html5 |
       weasyprint --base-url . - report.pdf
-->

Repository: [github.com/AyushC-0/DevOps_Endterm](https://github.com/AyushC-0/DevOps_Endterm)

## 1. Introduction

The aim of this project was to deploy a small web app on a Linux server and manage it in the way a DevOps engineer would. Along with running the application, the work involved setting up a reverse proxy, securing the server, monitoring its health and documenting the setup so another person could reproduce it.

The server ran Ubuntu 24.04.5 LTS inside WSL2 with systemd enabled and NAT networking. The application was built using Python Flask and Gunicorn. Flask has two endpoints: `/` returns the hostname, version and environment, while `/health` returns a JSON health response.

### Architecture

![Architecture of the deployed application.](architecture.svg){.architecture}

nginx listens on ports 80 and 443. HTTP requests are redirected to HTTPS, and nginx forwards the request to Gunicorn on the local address `127.0.0.1:8000`. Gunicorn runs Flask as the dedicated service user, `appsvc`. The monitoring service regularly checks the app and system resources.

The initial server checks confirmed the following actual output:

```text
Description:    Ubuntu 24.04.5 LTS
PID 1: systemd
running
Passwordless sudo check passed
WSL networking mode: nat
```

The original command output is available in `docs/evidence/00-preflight.txt`. The screenshots in this report were captured from a real terminal on the same WSL host. Screenshots of earlier fault tests are labelled as recorded transcripts.

<div class="page-break"></div>

## 2. Server setup and application deployment

The required packages were installed using apt, including nginx, OpenSSH, UFW, Python virtual environment support and network diagnostic tools. A system account named `appsvc` was created with the non-login shell `/usr/sbin/nologin`.

The application was placed in `/opt/devopsapp/app`, with its own virtual environment at `/opt/devopsapp/venv`. Both settings files are stored in `/etc/devopsapp`. Application files and settings are owned by root and readable by the app group, while the virtual environment belongs to appsvc. This limits the permissions available to the running application.

The permissions were checked using `ls -ld`. These are selected lines from the original deployment output.

```text
drwxr-x--- 2 root   appsvc 4096 Dec 18 19:04 /etc/devopsapp
drwx------ 2 root   root   4096 Dec 18 19:04 /etc/nginx/devopsapp-tls
drwxr-x--- 4 root   appsvc 4096 Dec 18 19:03 /opt/devopsapp
drwxr-x--- 2 root   appsvc 4096 Dec 18 19:03 /opt/devopsapp/app
drwxr-x--- 5 appsvc appsvc 4096 Dec 18 19:03 /opt/devopsapp/venv
drwxr-x--- 2 root   appsvc 4096 Dec 18 19:03 /var/log/devopsapp
```

The systemd service starts Gunicorn automatically and restarts it if it fails. It reads the environment from `/etc/devopsapp/app.env`, and Flask loads the app configuration from `app.conf`. Gunicorn's listener is accessible only through loopback. The unit also uses NoNewPrivileges, ProtectSystem, ProtectHome and PrivateTmp.

![Terminal screenshot showing active services, HTTP redirection, HTTPS responses and the loopback listener.](screenshots/deployment.png)

The screenshot shows the actual HTTP 301 redirect, the application JSON, a healthy response using the local certificate and the Gunicorn listener. Full deployment output is in `docs/evidence/01-deployment.txt`.

<div class="page-break"></div>

## 3. Networking and security

SSH was first started through systemd, and a separate key-based login to localhost was tested before making changes. The original configuration was backed up. After installing the SSH hardening settings, `sshd -t` was used to validate the configuration and another key-based login was tested after reloading the service. Password and root login are disabled.

UFW was configured to deny incoming connections by default and allow outgoing traffic. The only inbound TCP ports allowed are 22 for SSH, 80 for HTTP and 443 for HTTPS. The nftables backend worked in this WSL environment.

![Live terminal screenshot showing the effective SSH settings and active UFW rules.](screenshots/security.png)

### How a request reaches the application

When a client enters a URL, name resolution finds the server's IP address. For localhost the address is on the loopback interface. For a remote domain, DNS can resolve its address, and IP routing moves the packets across networks. TCP establishes the connection using its three-way handshake. On port 443, TLS negotiates encryption and checks the server's certificate when it is trusted.

nginx receives the HTTP request after decrypting it, then opens a separate TCP connection to Gunicorn on port 8000. Gunicorn passes the request to Flask, which returns the JSON response. nginx sends the response back to the client over the encrypted connection. In OSI terms, HTTP and DNS are application-layer protocols, TCP is the transport layer and IP is the network layer. Ethernet and Wi-Fi operate at the link and physical layers.

The network checks included `ping -c 2 -W 3 localhost` (0% packet loss) and `dig +noall +answer example.com`, which returned DNS A records. The full results are in `docs/evidence/02-security.txt`.

<div class="page-break"></div>

## 4. Troubleshooting

Two faults were introduced deliberately to understand how application and network failures behave.

### Stopping the application

The Gunicorn service was stopped using `sudo systemctl stop devopsapp.service`. The nginx server was still working, but a request to the health endpoint returned HTTP 502 Bad Gateway. The service status was inactive, and `ss` showed no listener on port 8000. A direct curl request to that port also failed with exit code 7. The nginx error log reported a refused connection to the upstream server.

Starting `devopsapp.service` again restored the listener. The health endpoint returned HTTP 200 after the workers finished starting.

### Blocking the HTTPS port

A temporary iptables OUTPUT rule rejected traffic to localhost port 443. The request failed to connect even though nginx and Gunicorn were active. A direct request to port 8000 returned the healthy JSON response. The rejection rule counter recorded one packet and 60 bytes, which helped confirm the network rule caused the failure.

The exact temporary rule was removed, and an HTTPS request returned HTTP 200 again. UFW remained active.

![Real terminal screenshot of selected lines from the original recorded service and port fault transcripts.](screenshots/troubleshooting.png)

The important difference was what the client saw. A 502 response meant nginx was reachable but its upstream application was unavailable. A TCP connection failure meant the connection could not reach the HTTPS endpoint. The complete commands, journal excerpts and recovery steps are in `docs/troubleshooting.md`.

<div class="page-break"></div>

## 5. Monitoring and automation

The Bash script `scripts/healthcheck.sh` checks disk usage, memory availability, CPU utilization and the application health endpoint. It writes timestamped results to `/var/log/devopsapp/monitor.log`. The CPU value is calculated by comparing two samples from `/proc/stat`. The endpoint check uses timeouts and requires HTTP 200 with JSON status equal to `ok`.

Resource warnings are triggered at 80% and critical alerts at 90% by default. Both thresholds can be changed through environment variables. The script returns 0 for a healthy result, 1 for a warning, 2 for a critical result, 64 for invalid input and 74 for execution or logging errors. Tests confirmed that stopping the application produced a critical alert and restarting it restored the healthy result.

A systemd timer runs the monitor every minute as appsvc. ShellCheck and Bash syntax validation passed for both shell scripts.

![Terminal screenshot of live monitoring and lint checks, followed by recorded provisioning test outputs.](screenshots/monitoring.png)

The `scripts/setup.sh` script automates package installation, service account creation, app deployment, nginx TLS configuration, SSH hardening, UFW and the monitoring timer. It checks the operating system and permissions, backs up modified settings, validates configurations and confirms SSH key login before and after hardening.

A dry-run and two full reruns returned exit code 0, with the same certificate fingerprint before and after each setup. An independent QA check later ran setup a third time successfully. The scripts and evidence are included in the repository.

<div class="page-break"></div>

## 6. Git workflow and conclusion

The project was maintained in a public GitHub repository. Monitoring and security were developed on separate feature branches using Git worktrees, then merged through actual pull requests.

- [PR #1 – Monitoring](https://github.com/AyushC-0/DevOps_Endterm/pull/1)
- [PR #2 – Security hardening](https://github.com/AyushC-0/DevOps_Endterm/pull/2)

![Terminal screenshot showing the merged pull requests, commit history and published v1.0 release.](screenshots/git-workflow.png)

A planned conflict was created by editing the same README line on both branches. After the monitoring branch merged, merging main into the security branch produced the following actual output:

```text
Auto-merging README.md
CONFLICT (content): Merge conflict in README.md
Automatic merge failed; fix conflicts and then commit the result.
```

The conflict markers were removed manually and both descriptions were combined. The resolved README kept the SSH and firewall instructions as well as the monitoring information. Commit `f43c89e` records the resolution. The screenshot shows 23 commits at the time it was captured and the published [v1.0 release](https://github.com/AyushC-0/DevOps_Endterm/releases/tag/v1.0).

The main outcome was a working Flask app running inside systemd, reachable through nginx with HTTPS, restricted by UFW and monitored automatically. The testing took place on WSL2 with NAT networking. UFW worked with nftables, although other WSL kernels may require iptables-legacy. A separate clean Ubuntu VM and external LAN or public reachability were outside the executed tests. The local self-signed certificate requires explicit trust to verify the server's identity.

The README, scripts, configuration templates, troubleshooting notes and evidence provide the steps needed to review and reproduce the project.
