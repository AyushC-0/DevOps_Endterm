# Troubleshooting exercises

Both faults were deliberately induced and reversed on the running WSL2 Ubuntu deployment. The commands and real outputs are in [service-fault evidence](evidence/03-service-fault.txt) and [port-fault evidence](evidence/04-port-fault.txt).

## 1. Upstream process stopped

**Baseline.** HTTPS `/health` returned status 200.

**Fault injection.**

```bash
sudo systemctl stop devopsapp.service
curl -ki --max-time 5 https://localhost/health
```

```text
HTTP/1.1 502 Bad Gateway
Server: nginx/1.24.0 (Ubuntu)
```

Nginx is reachable and returns a valid HTTP response over TLS. The 502 indicates an upstream failure.

**Diagnosis.**

```bash
systemctl status devopsapp.service --no-pager -n 5
sudo journalctl -u devopsapp.service -n 10 --no-pager
sudo ss -ltnp '( sport = :8000 )'
curl -sS --max-time 3 http://127.0.0.1:8000/health
sudo tail -n 2 /var/log/nginx/devopsapp-error.log
```

Actual status, port and nginx log excerpts:

```text
Active: inactive (dead) since Fri 2026-12-18 19:11:57 IST; 59ms ago
Dec 18 19:11:57 NEO systemd[1]: Stopped devopsapp.service - DevOps Endterm Flask application.
State Recv-Q Send-Q Local Address:Port Peer Address:PortProcess
curl: (7) Failed to connect to 127.0.0.1 port 8000 after 0 ms: Couldn't connect to server
curl exit=7
2026/12/18 19:11:57 [error] 3695#3695: *24 connect() failed (111: Connection refused)
```

**Root cause.** systemd stopped Gunicorn gracefully, leaving nginx configured to forward to a loopback TCP port with no listener. The nginx error log confirmed a refused upstream connection. `Restart=on-failure` does not restart a deliberately stopped unit.

**Recovery.** Start the service, wait for Gunicorn workers to become ready and verify the response through nginx. The first readiness check still observed 502. The subsequent check succeeded. The test also had an EXIT trap to start the service on unexpected failure.

```bash
sudo systemctl start devopsapp.service
curl -fki --max-time 5 https://localhost/health
systemctl is-active devopsapp.service
sudo ss -ltnp '( sport = :8000 )'
```

```text
HTTP/1.1 200 OK
Content-Type: application/json
{"status":"ok"}
active
```

## 2. HTTPS port rejected

**Fault injection.** Add a narrowly scoped temporary IPv4 OUTPUT reject for localhost TCP port 443. This avoids changing the SSH policy or persistent UFW rules.

```bash
sudo iptables -I OUTPUT 1 -p tcp -d 127.0.0.1 --dport 443 \
  -m comment --comment devopsapp-demo-reject -j REJECT --reject-with tcp-reset
curl -4ksS --max-time 3 https://localhost/health
```

```text
curl: (7) Failed to connect to localhost port 443 after 2 ms: Couldn't connect to server
curl exit=7
```

**Diagnosis.** The forced IPv4 test cannot establish TCP. Unlike the earlier 502, there is no HTTP response.

```bash
systemctl is-active nginx devopsapp
sudo ss -ltn '( sport = :443 or sport = :8000 )'
curl -sS --max-time 3 http://127.0.0.1:8000/health
sudo iptables -L OUTPUT -n -v --line-numbers | grep devopsapp-demo-reject
```

```text
active
active
{"status":"ok"}
1        1    60 REJECT     6    --  *      *       0.0.0.0/0            127.0.0.1            tcp dpt:443 /* devopsapp-demo-reject */ reject-with tcp-reset
```

**Root cause.** Both services remain active and `ss` showed the nginx and Gunicorn listeners. The incremented packet counter on the temporary rule proves that the firewall rejected the TCP connection before it could reach nginx.

**Recovery.** Delete that exact rule. The test included an EXIT trap for removal if a command failed.

```bash
sudo iptables -D OUTPUT -p tcp -d 127.0.0.1 --dport 443 \
  -m comment --comment devopsapp-demo-reject -j REJECT --reject-with tcp-reset
curl -4fki --max-time 5 https://localhost/health
sudo ufw status
```

```text
HTTP/1.1 200 OK
{"status":"ok"}
Temporary rule no longer present
Status: active
```

The final UFW status still listed only 22/tcp, 80/tcp and 443/tcp for IPv4 and IPv6. Both fault exercises completed with the expected application state restored.
