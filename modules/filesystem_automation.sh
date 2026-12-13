#!/usr/bin/env bash

# InfraWatch - Filesystem Automation Module
# Automates safe directory creation, file archiving, and archive cleanup.

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/.." && pwd -P)"

DATA_DIR="$PROJECT_ROOT/data"
ARCHIVE_DIR="$DATA_DIR/archives"
REPORT_DIR="$DATA_DIR/reports"

initialize_directories() {
    mkdir -p -- "$ARCHIVE_DIR" "$REPORT_DIR" || {
        echo "ERROR: Unable to create InfraWatch directories." >&2
        return 1
    }

    echo "[OK] Filesystem directories initialized."
    echo "Archives : $ARCHIVE_DIR"
    echo "Reports  : $REPORT_DIR"
}

archive_file() {
    local source_path="$1"
    local resolved_path source_dir source_name timestamp archive_path

    if [[ -z "$source_path" ]]; then
        echo "ERROR: Please provide a file path to archive." >&2
        return 1
    fi

    if [[ -L "$source_path" || ! -f "$source_path" ]]; then
        echo "ERROR: Source must be an existing regular file, not a symbolic link." >&2
        return 1
    fi

    resolved_path="$(realpath -e -- "$source_path")" || {
        echo "ERROR: Unable to resolve source file." >&2
        return 1
    }

    source_dir="$(dirname -- "$resolved_path")"
    source_name="$(basename -- "$resolved_path")"
    timestamp="$(date '+%Y%m%d_%H%M%S')"

    mkdir -p -- "$ARCHIVE_DIR" || return 1

    archive_path="$ARCHIVE_DIR/infrawatch-${source_name}-${timestamp}.tar.gz"

    if [[ -e "$archive_path" ]]; then
        echo "ERROR: Archive already exists: $archive_path" >&2
        return 1
    fi

    if tar -czf "$archive_path" -C "$source_dir" -- "$source_name"; then
        echo "[OK] File archived successfully."
        echo "Archive: $archive_path"
    else
        echo "ERROR: File archiving failed." >&2
        rm -f -- "$archive_path"
        return 1
    fi
}

cleanup_archives() {
    local retention_days="${1:-30}"

    if [[ ! "$retention_days" =~ ^[0-9]+$ ]]; then
        echo "ERROR: Retention period must be a non-negative integer." >&2
        return 1
    fi

    if [[ ! -d "$ARCHIVE_DIR" ]]; then
        echo "[INFO] Archive directory does not exist. Nothing to clean."
        return 0
    fi

    echo "[INFO] Removing InfraWatch archives older than $retention_days days..."

    find "$ARCHIVE_DIR" \
        -maxdepth 1 \
        -type f \
        -name 'infrawatch-*.tar.gz' \
        -mtime "+$retention_days" \
        -print \
        -delete

    echo "[OK] Archive cleanup completed."
}

show_usage() {
    echo "InfraWatch - Filesystem Automation"
    echo
    echo "Usage:"
    echo "  $0 init"
    echo "  $0 archive <file_path>"
    echo "  $0 cleanup [retention_days]"
}

main() {
    case "${1:-}" in
        init)
            initialize_directories
            ;;
        archive)
            if [[ $# -ne 2 ]]; then
                show_usage
                return 1
            fi
            archive_file "$2"
            ;;
        cleanup)
            if [[ $# -gt 2 ]]; then
                show_usage
                return 1
            fi
            cleanup_archives "${2:-30}"
            ;;
        *)
            show_usage
            return 1
            ;;
    esac
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
    exit $?
fi
