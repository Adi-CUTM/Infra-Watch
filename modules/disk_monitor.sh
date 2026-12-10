#!/usr/bin/env bash

# InfraWatch - Disk Monitoring Module
# Monitors filesystem usage and reports capacity status.

DISK_WARNING_THRESHOLD="${DISK_WARNING_THRESHOLD:-80}"
DISK_CRITICAL_THRESHOLD="${DISK_CRITICAL_THRESHOLD:-90}"
DISK_MONITOR_PATH="${DISK_MONITOR_PATH:-/}"

validate_disk_thresholds() {
    if [[ ! "$DISK_WARNING_THRESHOLD" =~ ^[0-9]+$ ]] ||
       [[ ! "$DISK_CRITICAL_THRESHOLD" =~ ^[0-9]+$ ]] ||
       (( DISK_WARNING_THRESHOLD > 100 || DISK_CRITICAL_THRESHOLD > 100 )) ||
       (( DISK_WARNING_THRESHOLD >= DISK_CRITICAL_THRESHOLD )); then
        echo "ERROR: Invalid disk thresholds." >&2
        return 1
    fi
}

get_disk_stats() {
    local path="${1:-/}"

    if [[ ! -d "$path" ]]; then
        echo "ERROR: Monitoring path does not exist: $path" >&2
        return 1
    fi

    df -P -- "$path" | awk '
        NR == 2 {
            gsub(/%/, "", $5)
            print $5 "|" $6 "|" $4
            found = 1
        }
        END {
            if (!found) exit 1
        }
    '
}

get_disk_status() {
    local usage="$1"

    if [[ ! "$usage" =~ ^[0-9]+$ ]] || (( usage > 100 )); then
        echo "UNKNOWN"
        return 1
    fi

    if (( usage >= DISK_CRITICAL_THRESHOLD )); then
        echo "CRITICAL"
    elif (( usage >= DISK_WARNING_THRESHOLD )); then
        echo "WARNING"
    else
        echo "NORMAL"
    fi
}

run_disk_monitor() {
    local stats usage mount_point available_kb status

    validate_disk_thresholds || return 2

    echo "=========================================="
    echo "       InfraWatch - Disk Monitor"
    echo "=========================================="
    printf "Hostname : %s\n" "$(hostname)"
    printf "Date     : %s\n" "$(date '+%Y-%m-%d %H:%M:%S')"
    echo "------------------------------------------"
    echo "[INFO] Checking filesystem usage..."

    if ! stats="$(get_disk_stats "$DISK_MONITOR_PATH")"; then
        echo "ERROR: Unable to collect disk statistics." >&2
        return 2
    fi

    IFS='|' read -r usage mount_point available_kb <<< "$stats"

    if [[ ! "$usage" =~ ^[0-9]+$ ]] ||
       [[ ! "$available_kb" =~ ^[0-9]+$ ]]; then
        echo "ERROR: Invalid disk statistics received." >&2
        return 2
    fi

    status="$(get_disk_status "$usage")"

    echo "Filesystem Path : $DISK_MONITOR_PATH"
    echo "Mount Point     : $mount_point"
    printf "Disk Usage      : %s%%\n" "$usage"
    echo "Available Space : ${available_kb} KB"
    echo "------------------------------------------"
    echo "Disk Status     : $status"
    echo "=========================================="

    case "$status" in
        NORMAL)
            echo "[OK] Disk usage is within limits."
            return 0
            ;;
        WARNING)
            echo "[WARNING] Disk usage has reached the warning threshold."
            return 1
            ;;
        CRITICAL)
            echo "[CRITICAL] Disk usage has reached the critical threshold."
            return 2
            ;;
        *)
            echo "ERROR: Unable to determine disk status." >&2
            return 2
            ;;
    esac
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    run_disk_monitor
    exit $?
fi
