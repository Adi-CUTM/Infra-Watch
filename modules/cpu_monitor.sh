#!/usr/bin/env bash

# ==========================================================
# InfraWatch - CPU Monitoring Module
# Version: 0.1.0
# Description: CPU utilization, load average and process monitoring
# ==========================================================

set -o pipefail

# Default configuration
CPU_WARNING_THRESHOLD="${CPU_WARNING_THRESHOLD:-80}"
CPU_CRITICAL_THRESHOLD="${CPU_CRITICAL_THRESHOLD:-95}"
CPU_SAMPLE_INTERVAL="${CPU_SAMPLE_INTERVAL:-1}"

# Read aggregate CPU counters from /proc/stat
get_cpu_stats() {
    awk '/^cpu / {
        total = 0
        for (i = 2; i <= 9; i++) {
            total += $i
        }

        idle = $5 + $6
        print total, idle
        exit
    }' /proc/stat
}

# Calculate CPU utilization over a sampling interval
get_cpu_usage() {
    local total1 idle1 total2 idle2

    read -r total1 idle1 < <(get_cpu_stats)

    if [[ -z "$total1" || -z "$idle1" ]]; then
        echo "ERROR: Unable to read CPU statistics." >&2
        return 1
    fi

    sleep "$CPU_SAMPLE_INTERVAL"

    read -r total2 idle2 < <(get_cpu_stats)

    if [[ -z "$total2" || -z "$idle2" ]]; then
        echo "ERROR: Unable to read CPU statistics." >&2
        return 1
    fi

    awk -v t1="$total1" -v i1="$idle1" \
        -v t2="$total2" -v i2="$idle2" '
        BEGIN {
            total_delta = t2 - t1
            idle_delta = i2 - i1

            if (total_delta <= 0 || idle_delta < 0 ||
                idle_delta > total_delta) {
                exit 1
            }

            usage = 100 * (total_delta - idle_delta) / total_delta

            printf "%.2f\n", usage
        }
    '
}

# Retrieve system load averages
get_cpu_load() {
    awk '{print $1, $2, $3}' /proc/loadavg
}

# Display the five highest CPU-consuming processes
get_top_processes() {
    ps -eo pid,comm,%cpu,%mem --sort=-%cpu | head -n 6
}

# Classify CPU utilization
get_cpu_status() {
    local usage="$1"

    awk -v usage="$usage" \
        -v warning="$CPU_WARNING_THRESHOLD" \
        -v critical="$CPU_CRITICAL_THRESHOLD" '
        BEGIN {
            if (usage >= critical)
                print "CRITICAL"
            else if (usage >= warning)
                print "WARNING"
            else
                print "NORMAL"
        }
    '
}

# Main monitoring function
run_cpu_monitor() {
    local usage status load

    echo "=========================================="
    echo "       InfraWatch - CPU Monitor"
    echo "=========================================="

    echo "Hostname : $(hostname)"
    echo "Date     : $(date '+%Y-%m-%d %H:%M:%S')"
    echo "CPU Cores: $(nproc)"
    echo "------------------------------------------"

    echo "[INFO] Measuring CPU utilization..."

    if ! usage=$(get_cpu_usage); then
        echo "[ERROR] CPU measurement failed."
        return 2
    fi

    status=$(get_cpu_status "$usage")
    load=$(get_cpu_load)

    echo "CPU Usage : ${usage}%"
    echo "Load Avg  : ${load}"
    echo "Status    : ${status}"

    echo "------------------------------------------"
    echo "Top 5 CPU-consuming processes:"
    get_top_processes

    echo "=========================================="

    case "$status" in
        CRITICAL)
            echo "[CRITICAL] CPU utilization is critically high!"
            return 2
            ;;
        WARNING)
            echo "[WARNING] CPU utilization exceeded threshold."
            return 1
            ;;
        NORMAL)
            echo "[OK] CPU utilization is within limits."
            return 0
            ;;
    esac
}

# Execute only when directly invoked, not when sourced
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then

    if [[ ! "$CPU_SAMPLE_INTERVAL" =~ ^[0-9]+([.][0-9]+)?$ ]] ||
       ! awk -v n="$CPU_SAMPLE_INTERVAL" 'BEGIN {exit !(n > 0)}'; then
        echo "ERROR: Sampling interval must be a positive number." >&2
        exit 2
    fi

    if ! awk -v w="$CPU_WARNING_THRESHOLD" \
        -v c="$CPU_CRITICAL_THRESHOLD" '
        BEGIN {
            exit !(w >= 0 && c <= 100 && w < c)
        }
    '; then
        echo "ERROR: Invalid CPU thresholds." >&2
        exit 2
    fi

    run_cpu_monitor
    exit $?
fi
