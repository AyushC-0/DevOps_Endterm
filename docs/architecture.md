# Architecture

The server is Ubuntu 24.04 running systemd. nginx terminates TLS and forwards requests
over the loopback interface to Gunicorn, which runs Flask workers as the non-login
`appsvc` account. The service is enabled to start with the system and restarts after failures.
Application configuration and environment variables are loaded from /etc/devopsapp.

```mermaid
flowchart LR
    Client["Browser or curl"] -->|"TCP 80"| HTTP["nginx HTTP"]
    HTTP -->|"301 HTTPS"| Client
    Client -->|"TCP 443, TLS"| HTTPS["nginx HTTPS"]
    HTTPS -->|"HTTP over loopback"| Gunicorn["Gunicorn 127.0.0.1:8000"]
    Gunicorn --> Flask["Flask / and /health"]
    Systemd["systemd devopsapp.service"] --> Gunicorn
    Config["/etc/devopsapp/"] --> Gunicorn
    Timer["systemd monitor timer"] --> Monitor["healthcheck.sh"]
    Monitor --> HTTPS
    Monitor --> Logs["/var/log/devopsapp/monitor.log"]
```

ASCII fallback:

```text
[Client] -- TCP 80 --> [nginx] -- 301 HTTPS --> [Client]
[Client] == TCP 443 / TLS ==> [nginx] -- loopback HTTP --> [Gunicorn] --> [Flask]
                            UFW              127.0.0.1:8000
                                               ^ systemd
                                               | /etc/devopsapp/
[systemd timer] --> [healthcheck.sh] --> [HTTPS /health + system metrics]
                              |
                              v
                  /var/log/devopsapp/monitor.log
```

## Deployment and privilege boundaries

| Path | Owner and intended access |
| --- | --- |
| /opt/devopsapp | root:appsvc, 0750 |
| /opt/devopsapp/app | root:appsvc, 0750; application code 0640 |
| /opt/devopsapp/venv | appsvc:appsvc, 0750 |
| /etc/devopsapp | root:appsvc, 0750; config files 0640 |
| /var/log/devopsapp | root:appsvc, 0750 |
| /etc/nginx/devopsapp-tls | root:root, 0700; private key 0600 |

The app cannot bind privileged ports or write system files. nginx uses its privileged
master to read the TLS key and bind ports, with unprivileged workers serving requests.
The unit's NoNewPrivileges, ProtectSystem, ProtectHome and PrivateTmp restrict the app.
The loopback-only upstream is inaccessible directly from other machines; UFW governs
incoming traffic to the VM. Live ownership and listeners are in [deployment evidence](evidence/01-deployment.txt).

## WSL2

The live target is WSL2 NAT mode. Linux services are reachable from inside WSL and
normally from the Windows host through localhost forwarding. Access from other hosts
requires separate host network configuration. The demonstration does not change Windows
firewall, port forwarding or WSL networking mode. A clean Ubuntu VM uses the same
service files and setup script. A self-signed certificate is appropriate for local
demonstration; clients must trust the certificate explicitly for identity verification.
