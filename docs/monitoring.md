# Monitoring and alerts

The Bash monitor runs under the unprivileged `appsvc` account and appends lines
to `/var/log/devopsapp/monitor.log` (0640). Each line includes an ISO 8601
timestamp and severity. Output also appears in the systemd journal.

| Metric | Measurement |
| --- | --- |
| Disk | `df --output=pcent` on the filesystem containing `/opt/devopsapp` |
| Memory | Percentage of MemTotal unavailable according to /proc/meminfo |
| CPU | Difference between two /proc/stat snapshots, excluding idle and I/O wait |
| Application | HTTPS request via nginx, HTTP 200 response and JSON status equal to ok |

Default resource thresholds are WARN at 80% and CRIT at 90%. A health
endpoint failure is immediately critical regardless of resource utilization.
Curl bounds the connection to two seconds and the full request to five
seconds. The default HTTPS localhost endpoint accepts the demo self-signed
certificate. A custom HTTPS URL uses normal certificate validation.

## Run and inspect

```bash
scripts/healthcheck.sh --help
sudo -u appsvc /opt/devopsapp/app/healthcheck.sh
sudo -u appsvc env WARN_THRESHOLD=1 CRIT_THRESHOLD=100 /opt/devopsapp/app/healthcheck.sh
sudo tail -n 20 /var/log/devopsapp/monitor.log
systemctl list-timers --all devopsapp-monitor.timer
sudo journalctl -u devopsapp-monitor.service -n 30
```

The low threshold example exercises warning handling without consuming extra
resources. The timer starts the service 30 seconds after boot and schedules
another check every 60 seconds. Inspecting the service after a successful run
shows it inactive because it is a oneshot. The timer remains active.

Exit codes and service behavior:

| Code | Meaning |
| --- | --- |
| 0 | Healthy |
| 1 | Warning threshold crossed (logged, accepted by systemd) |
| 2 | Critical resource or endpoint failure (failed systemd run) |
| 64 | Invalid argument, variable, or missing dependency |
| 74 | Monitor execution or logging failure |

Configuration overrides and the allowed interval range are described by
`--help`. The app service can be unavailable while the monitor runs, since
the timer and its service are independent of Gunicorn.

See [captured monitor evidence](evidence/03-monitoring.txt) for actual command
output, thresholds, timer status, and a deliberate failure test.
