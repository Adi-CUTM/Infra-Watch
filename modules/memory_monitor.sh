#!/usr/bin/env bash

# ==========================================================
# InfraWatch - Memory Monitoring Module
# Version: 0.1.0
# Description: RAM and swap utilization monitoring
# ==========================================================

set -o pipefail

# Default configuration
MEMORY_WARNING_THRESHOLD="${MEMORY_WARNING_THRESHOLD:-80}"
MEMORY_CRITICAL_THRESHOLD="${MEMORY_CRITICAL_THRESHOLD:-95}"

# Read memory statistics from /proc/meminfo
get_memory_stats() {
    awk '
        /^MemTotal:/     { total = $2 }
        /^MemAvailable:/ { available = $2 }
        /^SwapTotal:/    { swap_total = $2 }
        /^SwapFree:/     { swap_free = $2 }

        END {
            if (total <= 0 || available < 0 ||
                available > total || swap_free > swap_total) {
                exit 1
            }

            used = total - available

            if (swap_total > 0)
                swap_used = swap_total - swap_free
            else
                swap_used = 0

            memory_percent = (used / total) * 100

            if (swap_total > 0)
                swap_percent = (swap_used / swap_total) * 100
            else
                swap_percent = 0

            printf "%.0f %.0f %.0f %.2f %.0f %.0f %.2f\n", \
                total, used, available, memory_percent, \
                swap_total, swap_used, swap_percent
        }
    ' /proc/meminfo
}

# Convert KB into human-readable units
format_memory() {
    awk -v kb="$1" 'BEGIN {
        if (kb >= 1048576)
            printf "%.2f GiB", kb / 1048576
        else
            printf "%.2f MiB", kb / 1024
    }'
}

# Classify memory utilization
get_memory_status() {
    local usage="$1"

    awk -v usage="$usage" \
        -v warning="$MEMORY_WARNING_THRESHOLD" \
        -v critical="$MEMORY_CRITICAL_THRESHOLD" '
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

# Main memory monitoring function
run_memory_monitor() {
    local stats
    local total used available memory_percent
    local swap_total swap_used swap_percent
    local status

    echo "=========================================="
    echo "      InfraWatch - Memory Monitor"
    echo "=========================================="

    echo "Hostname : $(hostname)"
    echo "Date     : $(date '+%Y-%m-%d %H:%M:%S')"
    echo "------------------------------------------"

    echo "[INFO] Collecting memory statistics..."

    if ! stats=$(get_memory_stats); then
        echo "[ERROR] Unable to retrieve memory statistics."
        return 2
    fi

    read -r total used available memory_percent \
        swap_total swap_used swap_percent <<< "$stats"

    status=$(get_memory_status "$memory_percent")

    echo "RAM Total     : $(format_memory "$total")"
    echo "RAM Used      : $(format_memory "$used")"
    echo "RAM Available : $(format_memory "$available")"
    echo "RAM Usage     : ${memory_percent}%"

    echo "------------------------------------------"

    echo "Swap Total    : $(format_memory "$swap_total")"
    echo "Swap Used     : $(format_memory "$swap_used")"
    echo "Swap Usage    : ${swap_percent}%"

    echo "------------------------------------------"
    echo "Memory Status : ${status}"
    echo "=========================================="

    case "$status" in
        CRITICAL)
            echo "[CRITICAL] Memory utilization is critically high!"
            return 2
            ;;
        WARNING)
            echo "[WARNING] Memory utilization exceeded threshold."
            return 1
            ;;
        NORMAL)
            echo "[OK] Memory utilization is within limits."
            return 0
            ;;
    esac
}

# Execute only when directly invoked
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then

    if ! awk \
        -v w="$MEMORY_WARNING_THRESHOLD" \
        -v c="$MEMORY_CRITICAL_THRESHOLD" '
        BEGIN {
            exit !(w >= 0 && c <= 100 && w < c)
        }
    '; then
        echo "ERROR: Invalid memory thresholds." >&2
        exit 2
    fi

    run_memory_monitor
    exit $?
fi
