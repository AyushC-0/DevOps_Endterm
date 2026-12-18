# SSH and firewall security

The deployment uses the operator's existing Ed25519 public key. The private key never leaves the operator's account. The following procedure preserves local console access and checks the SSH connection before and after the configuration change.

## SSH hardening

Start the daemon through Ubuntu's service manager:

```bash
sudo systemctl enable --now ssh.service
sudo sshd -T
```

The first attempt to inspect effective SSH settings before starting the service failed with `Missing privilege separation directory: /run/sshd`. Starting the systemd service created its runtime directory. The operator's existing public key was initially absent from `~/.ssh/authorized_keys`, so it was appended after creating that file with mode 0600. Back up an existing file first. The `~/.ssh` directory must have mode 0700.

Open a separate key-only connection. The temporary trusted host file is populated from the local server's public host key so SSH verifies the target's identity.

```bash
known_hosts=$(mktemp)
printf 'localhost %s\n' "$(sudo cat /etc/ssh/ssh_host_ed25519_key.pub)" > "$known_hosts"
ssh -o BatchMode=yes -o PreferredAuthentications=publickey \
    -o PasswordAuthentication=no -o KbdInteractiveAuthentication=no \
    -o StrictHostKeyChecking=yes -o UserKnownHostsFile="$known_hosts" \
    -o HostKeyAlgorithms=ssh-ed25519 -o IdentitiesOnly=yes \
    -i ~/.ssh/id_ed25519 -o ConnectTimeout=5 localhost whoami
```

The login returned `atopc`. After the successful pre-change connection, save a backup with `cp -a`. Ubuntu's stock `sshd_config` already includes the drop-in directory before its defaults.

```bash
stamp=$(date +%Y%m%d%H%M%S)
sudo cp -a /etc/ssh/sshd_config "/etc/ssh/sshd_config.bak.$stamp"
# If the drop-in already exists, back it up with cp -a before installing.
sudo install -o root -g root -m 0644 configs/sshd-hardening.conf \
    /etc/ssh/sshd_config.d/00-devopsapp-hardening.conf
sudo sshd -t
sudo systemctl reload ssh.service
```

Repeat the separate SSH command after reload. A failed validation or login requires restoring the previous drop-in or moving the new drop-in out of the active configuration, validating and reloading again. The WSL terminal remains available for recovery.

Effective settings after reload (from [recorded evidence](evidence/02-security.txt)):

```text
port 22
permitrootlogin no
pubkeyauthentication yes
passwordauthentication no
kbdinteractiveauthentication no
authenticationmethods publickey
```

Remove the temporary known-hosts file after verification.

## Firewall

UFW manages the host's inbound network policy. Before changing its rules, back up `/etc/ufw` and `/etc/default/ufw` using `cp -a` and a timestamped destination.

```bash
sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw allow 22/tcp
sudo ufw allow 80/tcp
sudo ufw allow 443/tcp
sudo ufw --force enable
sudo ufw status verbose
```

These were the only explicit inbound allow rules on the live deployment, for both IPv4 and IPv6. SSH remained reachable after enabling UFW. HTTP reaches nginx on 80 and redirects to HTTPS on 443. Gunicorn is bound to 127.0.0.1:8000, so an external client cannot connect directly to the upstream service.

The WSL2 NAT host used the standard nftables backend (`iptables v1.8.10 (nf_tables)`). UFW activated successfully. If a different WSL2 instance has incompatible kernel support, check `sudo iptables -V`, `sudo ufw status verbose`, and the error before considering an iptables-legacy backend switch for both IPv4 and IPv6. Firewall behavior on WSL also depends on Windows networking and firewall rules. A local WSL connection tests Linux services but does not establish Internet reachability.

## Verification

```bash
curl -ksS --max-time 5 https://localhost/health
sudo ss -ltnp '( sport = :22 or sport = :80 or sport = :443 or sport = :8000 )'
ping -c 2 -W 3 localhost
dig +noall +answer localhost
dig +noall +answer example.com
```

The health endpoint returned `{"status":"ok"}`, ping had 0% packet loss, and DNS returned A records for localhost and example.com. The self-signed certificate requires `curl -k` for this demonstration unless the certificate is explicitly trusted. See [full output](evidence/02-security.txt) and [fault-injection tests](troubleshooting.md).
