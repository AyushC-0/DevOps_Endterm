#!/usr/bin/env bash
# Deploy the complete devopsapp stack on systemd-enabled Ubuntu.
set -Eeuo pipefail
export LC_ALL=C
umask 027

usage() {
    cat <<'HELP'
Usage: sudo scripts/setup.sh [--ssh-user USER] [--ssh-key PATH] [--dry-run]

The SSH user must be a non-root local account with a working authorized
public key and a readable local identity (default: ~/.ssh/id_ed25519).
The identity is used only to prove separate, key-only localhost connections
before and after SSH hardening. Existing application settings are preserved.
Use --dry-run for a non-mutating prerequisites and configuration file check.
HELP
}

die() {
    printf 'ERROR: %s\n' "$*" >&2
    exit 1
}

log() {
    printf '[%s] %s\n' "$(date -Is)" "$*"
}

ssh_user=${SUDO_USER:-}
ssh_key=
dry_run=false
while (($#)); do
    case "$1" in
        --ssh-user)
            (($# >= 2)) || die "--ssh-user requires a value"
            ssh_user=$2
            shift 2
            ;;
        --ssh-key)
            (($# >= 2)) || die "--ssh-key requires a value"
            ssh_key=$2
            shift 2
            ;;
        --dry-run) dry_run=true; shift ;;
        --help|-h) usage; exit 0 ;;
        *) die "Unknown argument: $1 (see --help)" ;;
    esac
done

(( EUID == 0 )) || die "Run with sudo. See --help."
[[ -n $ssh_user && $ssh_user != root ]] || die "Specify a non-root --ssh-user."
id "$ssh_user" >/dev/null 2>&1 || die "SSH user does not exist."
[[ $(id -u "$ssh_user") != 0 ]] || die "SSH user must be non-root."
ssh_home=$(getent passwd "$ssh_user" | cut -d: -f6)
ssh_key=${ssh_key:-"$ssh_home/.ssh/id_ed25519"}
[[ $ssh_key = /* ]] || die "Use an absolute --ssh-key path."
runuser -u "$ssh_user" -- test -r "$ssh_key" || die "SSH identity is not readable by $ssh_user."
[[ $(ps -p 1 -o comm=) == systemd ]] || die "systemd must be PID 1 (enable it on WSL first)."
[[ $(systemctl is-system-running) =~ ^(running|degraded)$ ]] || die "systemd is unavailable."
# Ubuntu's trusted release metadata is a shell-compatible assignment file.
# shellcheck disable=SC1091
. /etc/os-release
[[ ${ID:-} == ubuntu ]] || die "Target must be Ubuntu."

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
for file in app/app.py app/requirements.txt configs/app.conf configs/app.env.example \
    configs/devopsapp.service configs/nginx-devopsapp.conf configs/sshd-hardening.conf \
    configs/devopsapp-monitor.service configs/devopsapp-monitor.timer scripts/healthcheck.sh; do
    [[ -f $repo/$file ]] || die "Missing repository file: $file"
done
bash -n "$repo/scripts/healthcheck.sh"

if "$dry_run"; then
    log "Prerequisite checks passed. No changes made."
    log "Would install packages, deploy application and nginx TLS, verify SSH key login, configure UFW, and enable the monitor timer."
    log "Actual package, service, SSH and firewall validation occurs during a real setup."
    exit 0
fi

# Prevent concurrent setup processes from interleaving service/config changes.
exec 9>/run/lock/devopsapp-setup.lock
flock -n 9 || die "Another setup is running."

# Backup existing managed files only if their contents or permissions change.
# These variables tell callers which file needs restoring on validation failure.
last_backup=
last_changed=false
backup_file() {
    local path=$1
    last_backup="$path.bak.$(date +%Y%m%dT%H%M%S%N)"
    cp -a -- "$path" "$last_backup"
    log "Backed up $path to $last_backup"
}

install_managed() {
    local source=$1 destination=$2 owner=$3 group=$4 mode=$5
    last_backup=
    last_changed=false
    if [[ -e $destination || -L $destination ]]; then
        if [[ ! -L $destination ]] && cmp -s "$source" "$destination" &&
            [[ $(stat -c '%U:%G:%a' "$destination") == "$owner:$group:${mode#0}" ]]; then
            return 0
        fi
        backup_file "$destination"
    fi
    install -o "$owner" -g "$group" -m "$mode" "$source" "$destination"
    last_changed=true
}

ensure_permissions() {
    local path=$1 owner=$2 group=$3 mode=$4
    [[ -f $path && ! -L $path ]] || die "Expected a regular file: $path"
    if [[ $(stat -c '%U:%G:%a' "$path") != "$owner:$group:${mode#0}" ]]; then
        backup_file "$path"
        chown "$owner:$group" "$path"
        chmod "$mode" "$path"
    fi
}

restore_file() {
    local path=$1 backup=$2
    if [[ -n $backup ]]; then
        cp -a -- "$backup" "$path"
    elif [[ -e $path || -L $path ]]; then
        mv -- "$path" "$path.bak.failed.$(date +%Y%m%dT%H%M%S%N)"
    fi
}

known_hosts=
cert_temp=
ssh_pending=false
ssh_backup=
nginx_pending=false
nginx_backup=
nginx_site_changed=false
nginx_link_created=false
default_backup=
ssh_dropin=/etc/ssh/sshd_config.d/00-devopsapp-hardening.conf
nginx_site=/etc/nginx/sites-available/devopsapp
nginx_link=/etc/nginx/sites-enabled/devopsapp
default_link=/etc/nginx/sites-enabled/default
cleanup() {
    local status=$?
    set +e
    if ((status != 0)); then
        if "$ssh_pending"; then
            log "Restoring SSH configuration after failed validation."
            restore_file "$ssh_dropin" "$ssh_backup"
            if sshd -t; then systemctl reload ssh.service; fi
        fi
        if "$nginx_pending"; then
            log "Restoring nginx site configuration after failed validation."
            if "$nginx_site_changed"; then restore_file "$nginx_site" "$nginx_backup"; fi
            if "$nginx_link_created"; then unlink "$nginx_link"; fi
            if [[ -n $default_backup && -L $default_backup ]]; then mv -- "$default_backup" "$default_link"; fi
            if nginx -t; then systemctl reload nginx; fi
        fi
    fi
    if [[ -n $known_hosts ]]; then rm -f -- "$known_hosts"; fi
    if [[ -n $cert_temp ]]; then
        rm -f -- "$cert_temp/devopsapp.crt" "$cert_temp/devopsapp.key"
        rmdir -- "$cert_temp"
    fi
    return "$status"
}
trap cleanup EXIT
trap 'log "Setup failed at line $LINENO (exit $?)."' ERR

if [[ ! -d /var/log/devopsapp ]]; then
    install -d -o root -g root -m 0750 /var/log/devopsapp
fi
setup_log=/var/log/devopsapp/setup.log
if [[ ! -e $setup_log ]]; then
    install -o root -g root -m 0640 /dev/null "$setup_log"
fi
ensure_permissions "$setup_log" root root 0640
exec > >(tee -a "$setup_log") 2>&1
log "Installing missing Ubuntu packages."
packages=(nginx ufw openssh-server python3-venv openssl curl dnsutils iputils-ping shellcheck)
missing=()
for package in "${packages[@]}"; do
    if [[ $(dpkg-query -W -f='${Status}' "$package" 2>/dev/null || true) != 'install ok installed' ]]; then
        missing+=("$package")
    fi
done
if ((${#missing[@]})); then
    apt-get update
    DEBIAN_FRONTEND=noninteractive apt-get install -y "${missing[@]}"
fi

log "Creating least-privilege application account and directories."
if ! id appsvc >/dev/null 2>&1; then
    useradd --system --user-group --no-create-home --home-dir /opt/devopsapp --shell /usr/sbin/nologin appsvc
fi
[[ $(id -gn appsvc) == appsvc ]] || die "Existing appsvc account has unexpected primary group."
[[ $(getent passwd appsvc | cut -d: -f7) == /usr/sbin/nologin ]] || die "Existing appsvc account permits interactive login."
install -d -o root -g appsvc -m 0750 /opt/devopsapp /opt/devopsapp/app /etc/devopsapp /var/log/devopsapp
install -d -o appsvc -g appsvc -m 0750 /opt/devopsapp/venv
log "Installing application and dependencies."
install_managed "$repo/app/app.py" /opt/devopsapp/app/app.py root appsvc 0640
install_managed "$repo/app/requirements.txt" /opt/devopsapp/app/requirements.txt root appsvc 0640
if [[ ! -x /opt/devopsapp/venv/bin/python ]]; then
    runuser -u appsvc -- python3 -m venv /opt/devopsapp/venv
fi
runuser -u appsvc -- /opt/devopsapp/venv/bin/pip install --disable-pip-version-check --no-cache-dir -r /opt/devopsapp/app/requirements.txt
if [[ ! -e /etc/devopsapp/app.conf ]]; then
    install_managed "$repo/configs/app.conf" /etc/devopsapp/app.conf root appsvc 0640
else
    ensure_permissions /etc/devopsapp/app.conf root appsvc 0640
    log "Keeping existing /etc/devopsapp/app.conf"
fi
if [[ ! -e /etc/devopsapp/app.env ]]; then
    install_managed "$repo/configs/app.env.example" /etc/devopsapp/app.env root appsvc 0640
else
    ensure_permissions /etc/devopsapp/app.env root appsvc 0640
    log "Keeping existing /etc/devopsapp/app.env (upstream must match nginx)."
fi
install_managed "$repo/configs/devopsapp.service" /etc/systemd/system/devopsapp.service root root 0644
systemctl daemon-reload
systemctl enable devopsapp.service
systemctl restart devopsapp.service

log "Configuring nginx and the local self-signed certificate."
tls=/etc/nginx/devopsapp-tls
install -d -o root -g root -m 0700 "$tls"
if [[ ! -e $tls/devopsapp.crt && ! -e $tls/devopsapp.key ]]; then
    cert_temp=$(mktemp -d)
    openssl req -x509 -newkey rsa:2048 -sha256 -nodes -days 365 \
        -subj /CN=localhost -addext 'subjectAltName=DNS:localhost,IP:127.0.0.1,IP:::1' \
        -keyout "$cert_temp/devopsapp.key" -out "$cert_temp/devopsapp.crt"
    install_managed "$cert_temp/devopsapp.key" "$tls/devopsapp.key" root root 0600
    install_managed "$cert_temp/devopsapp.crt" "$tls/devopsapp.crt" root root 0644
else
    [[ -f $tls/devopsapp.crt && -f $tls/devopsapp.key ]] || die "Incomplete certificate/key pair; review $tls."
    ensure_permissions "$tls/devopsapp.key" root root 0600
    ensure_permissions "$tls/devopsapp.crt" root root 0644
    log "Keeping existing certificate and key."
fi
openssl x509 -in "$tls/devopsapp.crt" -checkend 0 -noout
if [[ -e $nginx_link || -L $nginx_link ]]; then
    [[ -L $nginx_link && $(readlink -f "$nginx_link") == "$nginx_site" ]] ||
        die "Unexpected existing nginx devopsapp site link."
fi
if [[ -e $default_link || -L $default_link ]]; then
    [[ -L $default_link && $(readlink -f "$default_link") == /etc/nginx/sites-available/default ]] ||
        die "Unexpected default nginx site; review it before setup."
fi
install_managed "$repo/configs/nginx-devopsapp.conf" "$nginx_site" root root 0644
if "$last_changed"; then
    nginx_pending=true
    nginx_site_changed=true
    nginx_backup=$last_backup
fi
if [[ ! -L $nginx_link ]]; then
    nginx_pending=true
    ln -s "$nginx_site" "$nginx_link"
    nginx_link_created=true
fi
if [[ -L $default_link ]]; then
    nginx_pending=true
    default_backup="/etc/nginx/sites-available/default.enabled.bak.$(date +%Y%m%dT%H%M%S%N)"
    mv -- "$default_link" "$default_backup"
fi
nginx -t
systemctl enable --now nginx
systemctl reload nginx
nginx_pending=false

log "Checking nginx HTTPS health through the actual upstream."
for attempt in 1 2 3 4 5; do
    if curl --silent --show-error --fail --max-time 5 --cacert "$tls/devopsapp.crt" https://localhost/health; then
        printf '\n'
        break
    fi
    ((attempt < 5)) || die "Application health failed."
    sleep 1
done
systemctl is-active --quiet devopsapp.service
systemctl is-active --quiet nginx

log "Starting OpenSSH and testing a separate public-key connection."
systemctl enable --now ssh.service
sshd -t
known_hosts=$(mktemp)
awk '{print "localhost " $1 " " $2}' /etc/ssh/ssh_host_ed25519_key.pub > "$known_hosts"
chown "$ssh_user" "$known_hosts"
chmod 0600 "$known_hosts"

test_key_login() {
    local remote_user
    remote_user=$(runuser -u "$ssh_user" -- ssh -F /dev/null -i "$ssh_key" \
        -o BatchMode=yes -o PreferredAuthentications=publickey -o PasswordAuthentication=no \
        -o KbdInteractiveAuthentication=no -o StrictHostKeyChecking=yes -o HostKeyAlgorithms=ssh-ed25519 \
        -o IdentitiesOnly=yes -o UserKnownHostsFile="$known_hosts" -o GlobalKnownHostsFile=/dev/null \
        -o ConnectTimeout=5 "$ssh_user@localhost" 'id -un') || return 1
    [[ $remote_user == "$ssh_user" ]]
}
test_key_login || die "Independent key-only login failed. Authorize the public key or unlock the identity, then retry."
log "Separate localhost public-key login succeeded."
install_managed "$repo/configs/sshd-hardening.conf" "$ssh_dropin" root root 0644
if "$last_changed"; then
    ssh_pending=true
    ssh_backup=$last_backup
fi
sshd -t
effective_ssh=$(sshd -T -C "user=$ssh_user,host=localhost,addr=127.0.0.1")
for setting in 'pubkeyauthentication yes' 'passwordauthentication no' \
    'kbdinteractiveauthentication no' 'permitrootlogin no' 'authenticationmethods publickey'; do
    grep -Fxq "$setting" <<< "$effective_ssh" || die "Effective SSH setting differs: $setting"
done
systemctl reload ssh.service
test_key_login || die "Public-key login failed after SSH reload."
ssh_pending=false
log "Validated SSH hardening and successful post-reload login."

log "Configuring UFW for SSH, HTTP and HTTPS."
# Existing unrelated firewall rules are an operator decision. Never reset UFW.
added_rules=$(ufw show added)
while IFS= read -r rule; do
    case "$rule" in
        ''|'(None)'|'Added user rules (see '\''ufw status'\'' for running firewall):'|\
        'ufw allow 22/tcp'|'ufw allow 80/tcp'|'ufw allow 443/tcp') ;;
        *) die "Unexpected existing UFW rule: $rule. Review before retrying." ;;
    esac
done <<< "$added_rules"
ufw_status=$(ufw status verbose)
if ! grep -Fxq 'Status: active' <<< "$ufw_status" ||
    ! grep -q 'Default: deny (incoming), allow (outgoing)' <<< "$ufw_status" ||
    ! grep -Fxq 'ufw allow 22/tcp' <<< "$added_rules" ||
    ! grep -Fxq 'ufw allow 80/tcp' <<< "$added_rules" ||
    ! grep -Fxq 'ufw allow 443/tcp' <<< "$added_rules"; then
    for path in /etc/default/ufw /etc/ufw/ufw.conf /etc/ufw/user.rules /etc/ufw/user6.rules; do
        [[ ! -e $path ]] || backup_file "$path"
    done
    ufw allow 22/tcp
    ufw allow 80/tcp
    ufw allow 443/tcp
    ufw default deny incoming
    ufw default allow outgoing
    ufw --force enable || die "UFW could not enable. On WSL check support for nftables/iptables; use legacy only if necessary."
fi
ufw_status=$(ufw status verbose)
printf '%s\n' "$ufw_status"
grep -Fxq 'Status: active' <<< "$ufw_status" || die "Firewall is not active."
grep -q 'Default: deny (incoming), allow (outgoing)' <<< "$ufw_status" || die "Unexpected firewall policy."
test_key_login || die "Public-key login failed after firewall setup."

log "Installing monitor script, persistent log and timer."
install_managed "$repo/scripts/healthcheck.sh" /opt/devopsapp/app/healthcheck.sh root appsvc 0750
if [[ ! -e /var/log/devopsapp/monitor.log ]]; then
    install -o appsvc -g appsvc -m 0640 /dev/null /var/log/devopsapp/monitor.log
else
    ensure_permissions /var/log/devopsapp/monitor.log appsvc appsvc 0640
fi
install_managed "$repo/configs/devopsapp-monitor.service" /etc/systemd/system/devopsapp-monitor.service root root 0644
install_managed "$repo/configs/devopsapp-monitor.timer" /etc/systemd/system/devopsapp-monitor.timer root root 0644
systemctl daemon-reload
systemctl enable --now devopsapp-monitor.timer
systemctl is-active --quiet devopsapp-monitor.timer
log "Setup complete. Verify via curl --cacert $tls/devopsapp.crt https://localhost/health"
