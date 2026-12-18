# DevOps Endterm — Flask deployment

A reproducible Ubuntu server deployment of a small Flask application using Gunicorn,
systemd, nginx and TLS. The project demonstrates service management, networking,
security, automation, monitoring and GitHub collaboration.

## Architecture

Client → nginx (80 → 443) → Gunicorn (127.0.0.1:8000) → Flask

## Operations

Use key-only SSH and maintain the restricted UFW inbound policy; monitor resource thresholds and the HTTPS health endpoint with the scheduled healthcheck.

See [the deployment plan](docs/PLAN.md) and [work log](docs/WORKLOG.md).
