# Shared implementation contract

| Item | Value |
| --- | --- |
| Application | devopsapp (Flask / Gunicorn), version 1.0 |
| Service user/group | appsvc, system account with nologin |
| Upstream | 127.0.0.1:8000 |
| systemd | devopsapp.service |
| Application | /opt/devopsapp/app |
| Virtual environment | /opt/devopsapp/venv |
| Configuration | /etc/devopsapp/app.conf, /etc/devopsapp/app.env |
| Configuration variables | APP_CONFIG, APP_HOST, APP_PORT, APP_VERSION, APP_ENV, GUNICORN_WORKERS |
| nginx | localhost, IPv4/IPv6 HTTP 80 redirect to HTTPS 443 |
| Certificate/key | /etc/nginx/devopsapp-tls/devopsapp.crt and devopsapp.key |
| Logs | /var/log/devopsapp/monitor.log, app journal, nginx access/error logs |
| Repository files | app/app.py, app/requirements.txt, configs/devopsapp.service, configs/app.conf, configs/app.env.example, configs/nginx-devopsapp.conf |
| Automation | scripts/setup.sh, scripts/healthcheck.sh, configs/devopsapp-monitor.service and .timer |
| Security | configs/sshd-hardening.conf, docs/troubleshooting.md, docs/evidence/ |
| Feature branches | feature/monitoring, feature/security-hardening |
| Final report | docs/report.md, docs/report.pdf |
| Target | Ubuntu 24.04 LTS; systemd required; WSL2 NAT is the live test environment |

Application code reads APP_CONFIG (INI section [app]) and environment overrides.
Gunicorn binds to the loopback address using APP_HOST and APP_PORT from the EnvironmentFile.
The service user owns the venv. Root owns application code and configuration, and the
service can read them. The monitor checks HTTPS through nginx by default and accepts
a self-signed local certificate for the demo. SSH hardening requires prior successful
public-key authentication in a separate localhost connection, and config validation.
The firewall permits inbound SSH, HTTP and HTTPS; outgoing traffic is allowed.
