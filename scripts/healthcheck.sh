#!/usr/bin/env bash
# Check system resources and the application's public health endpoint.
set -euo pipefail
set -E

usage() {
    cat <<'USAGE'
Usage: healthcheck.sh [--help]

Configure through environment variables:
  WARN_THRESHOLD    Resource warning percentage (default 80)
  CRIT_THRESHOLD    Resource critical percentage (default 90)
  DISK_PATH        Filesystem to check (default /opt/devopsapp)
  CPU_INTERVAL     CPU sampling interval in seconds (default 1, range 1-10)
  HEALTH_URL       Health endpoint (default https://localhost/health)
  MONITOR_LOG      Log file (default /var/log/devopsapp/monitor.log)

Only the default localhost URL accepts a self-signed certificate.
Exit codes: 0 healthy, 1 warning, 2 critical, 64 invalid input/dependency,
            74 monitor execution or logging error.
USAGE
}

fail_input() {
    printf 'healthcheck: %s\n' "$*" >&2
    exit 64
}

if [[ ${1:-} == --help || ${1:-} == -h ]]; then
    [[ $# -eq 1 ]] || fail_input 'unexpected arguments'
    usage
    exit 0
fi
[[ $# -eq 0 ]] || fail_input 'unexpected arguments (see --help)'

WARN_THRESHOLD=${WARN_THRESHOLD:-80}
CRIT_THRESHOLD=${CRIT_THRESHOLD:-90}
DISK_PATH=${DISK_PATH:-/opt/devopsapp}
CPU_INTERVAL=${CPU_INTERVAL:-1}
HEALTH_URL=${HEALTH_URL:-https://localhost/health}
MONITOR_LOG=${MONITOR_LOG:-/var/log/devopsapp/monitor.log}

for dependency in awk curl date df python3 sleep tee; do
    command -v "$dependency" >/dev/null || fail_input "missing dependency: $dependency"
done

[[ $WARN_THRESHOLD =~ ^[0-9]{1,3}$ && $CRIT_THRESHOLD =~ ^[0-9]{1,3}$ ]] ||
    fail_input 'thresholds must be integer percentages'
WARN_THRESHOLD=$((10#$WARN_THRESHOLD))
CRIT_THRESHOLD=$((10#$CRIT_THRESHOLD))
(( WARN_THRESHOLD >= 1 && WARN_THRESHOLD < CRIT_THRESHOLD && CRIT_THRESHOLD <= 100 )) ||
    fail_input 'thresholds must satisfy 1 <= WARN < CRIT <= 100'
[[ $CPU_INTERVAL =~ ^([1-9]|10)$ ]] || fail_input 'CPU_INTERVAL must be between 1 and 10 seconds'
[[ -e $DISK_PATH ]] || fail_input 'DISK_PATH does not exist'
[[ $HEALTH_URL =~ ^https?://[^[:space:]]+$ ]] || fail_input 'HEALTH_URL must be HTTP or HTTPS'
[[ -r /proc/stat && -r /proc/meminfo ]] || fail_input 'Linux resource data is unavailable'

if ! : >> "$MONITOR_LOG"; then
    printf 'healthcheck: cannot append to %s\n' "$MONITOR_LOG" >&2
    exit 74
fi

trap 'printf "healthcheck: unexpected failure at line %s\n" "$LINENO" >&2; exit 74' ERR

log() {
    printf '%s [%s] %s\n' "$(date --iso-8601=seconds)" "$1" "$2" | tee -a -- "$MONITOR_LOG"
}

result=0
check_metric() {
    local name=$1 percentage=$2
    if [[ ! $percentage =~ ^[0-9]{1,3}$ ]] || (( percentage > 100 )); then
        log ERROR "Unable to measure $name"
        exit 74
    fi
    if (( percentage >= CRIT_THRESHOLD )); then
        log CRIT "$name=${percentage}% (critical=${CRIT_THRESHOLD}%)"
        result=2
    elif (( percentage >= WARN_THRESHOLD )); then
        log WARN "$name=${percentage}% (warning=${WARN_THRESHOLD}%)"
        if (( result < 1 )); then result=1; fi
    else
        log INFO "$name=${percentage}%"
    fi
}

read_cpu() {
    local user nice system idle iowait irq softirq steal
    read -r _ user nice system idle iowait irq softirq steal _ < /proc/stat
    # Guest time is already included in the user and nice counters.
    printf '%s %s\n' "$((user + nice + system + idle + iowait + irq + softirq + steal))" "$((idle + iowait))"
}

disk=$(df --output=pcent -- "$DISK_PATH" | awk 'NR == 2 {gsub(/%/, "", $1); print $1}')
memory=$(awk '
    $1 == "MemTotal:" { total=$2 }
    $1 == "MemAvailable:" { available=$2; found=1 }
    END {
        if (!found || total <= 0 || available < 0 || available > total) exit 1
        printf "%d\n", 100 * (total - available) / total
    }
' /proc/meminfo)

read -r total_before idle_before < <(read_cpu)
sleep "$CPU_INTERVAL"
read -r total_after idle_after < <(read_cpu)
total_delta=$((total_after - total_before))
idle_delta=$((idle_after - idle_before))
if (( total_delta <= 0 || idle_delta < 0 || idle_delta > total_delta )); then
    log ERROR 'Unable to calculate CPU utilization from /proc/stat'
    exit 74
fi
cpu=$((100 * (total_delta - idle_delta) / total_delta))

check_metric disk "$disk"
check_metric memory "$memory"
check_metric cpu "$cpu"

curl_options=(--silent --show-error --connect-timeout 2 --max-time 5 --write-out $'\n%{http_code}')
if [[ $HEALTH_URL == https://localhost/health ]]; then
    curl_options+=(--insecure)
fi

if response=$(curl "${curl_options[@]}" -- "$HEALTH_URL"); then
    status=${response##*$'\n'}
    body=${response%$'\n'*}
    if [[ $status == 200 ]] && printf '%s' "$body" | python3 -c '
import json
import sys

data = json.load(sys.stdin)
sys.exit(0 if isinstance(data, dict) and data.get("status") == "ok" else 1)
' 2>/dev/null; then
        log INFO 'health=ok (HTTP 200, JSON status ok)'
    else
        log CRIT "health check failed (HTTP $status or invalid JSON status)"
        result=2
    fi
else
    curl_exit=$?
    log CRIT "health check failed (curl exit $curl_exit)"
    result=2
fi

case $result in
    0) log INFO 'overall=healthy' ;;
    1) log WARN 'overall=warning' ;;
    2) log CRIT 'overall=critical' ;;
esac
exit "$result"
