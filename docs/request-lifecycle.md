# HTTP request lifecycle

Example: a client visits https://localhost/health. The same sequence works for a DNS
name on a VM once the name resolves to that VM.

1. **Name resolution** (application layer). The resolver maps the hostname to an IP
   address using local host resolution or DNS. localhost typically resolves via local
   configuration to 127.0.0.1 or ::1. For a public name, the resolver checks its cache
   and may query DNS infrastructure using UDP or TCP port 53. DNS records map names
   to addresses; DNS does not carry the HTTP request.
2. **IP and routing** (network layer). The OS selects an interface and route to
   the destination address. For localhost, packets stay on loopback. For a remote
   VM, IP packets may cross routers; the link layer transports frames across each link.
   WSL2 NAT mediates external traffic through the Windows host.
3. **TCP connection** (transport layer). The client opens a source port and connects
   to server port 443 with the SYN, SYN-ACK, ACK handshake. TCP provides ordered,
   reliable byte delivery. UFW permits inbound TCP 443.
4. **TLS negotiation** (above TCP). nginx presents its certificate and negotiates
   encryption and session keys. A browser normally verifies the certificate chain and
   hostname. The demo certificate is self-signed, so `curl -k` skips peer verification;
   `curl --cacert` with the certificate performs verification.
5. **HTTP request** (application layer). The client sends GET /health and headers
   through the encrypted channel. If a client first visits TCP port 80, nginx sends
   HTTP 301 with the HTTPS location and the client establishes a new TLS connection.
6. **Reverse proxy and upstream**. nginx decrypts the HTTP message and opens a
   separate TCP connection to Gunicorn on 127.0.0.1:8000. It forwards the request
   and sets Host and X-Forwarded-* headers. Upstream HTTP remains inside the server.
7. **Application and response**. A Gunicorn worker calls the Flask endpoint, which
   returns JSON {"status":"ok"} and HTTP 200. nginx encrypts the response for the
   client on the original TLS connection. The client validates and displays the
   response. An unavailable upstream instead produces an nginx 502 Bad Gateway.

## Layer mapping

| TCP/IP layer | OSI layer(s) | Example |
| --- | --- | --- |
| Application | 5–7 | HTTP, DNS, TLS session/encryption |
| Transport | 4 | TCP ports and connection |
| Internet | 3 | IP addresses and routing |
| Link | 1–2 | Network interfaces, Ethernet/Wi-Fi frames |

Network checks complement each other: dig investigates DNS resolution, ping uses ICMP
to test IP reachability, ss shows local sockets, and curl tests the HTTP/TLS application path.
