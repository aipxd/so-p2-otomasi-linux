#!/usr/bin/env bash
# run_pipeline.sh - Monitoring -> backup -> kirim SFTP -> restore -> verifikasi
# Pemakaian: run_pipeline.sh [-c config] [-m batas_persen] [-s layanan]...
# Exit: 0 sukses | 1 parameter salah | 6 config tidak valid | 12 ditolak monitoring
#       13 restore/verifikasi gagal | selain itu mengikuti exit code backup.sh
set -u

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG="$DIR/config/backup.conf"
MAX_PERCENT=90
SERVICES=()

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] [$1] ${*:2}"
}

read_conf() {
    grep -E "^$1=" "$CONFIG" | tail -n 1 | cut -d= -f2-
}

parse_args() {
    local opt
    while getopts "c:m:s:h" opt; do
        case "$opt" in
            c) CONFIG="$OPTARG" ;;
            m) MAX_PERCENT="$OPTARG" ;;
            s) SERVICES+=("$OPTARG") ;;
            *) echo "Pemakaian: $0 [-c config] [-m batas_persen] [-s layanan]..."; exit 1 ;;
        esac
    done
    if [ "${#SERVICES[@]}" -eq 0 ]; then SERVICES=("ssh"); fi
}

main() {
    local src dest args=() svc rc archive tmp
    parse_args "$@"
    [ -f "$CONFIG" ] || { log ERROR "Config tidak ada: $CONFIG"; exit 6; }
    src=$(read_conf SRC_DIR); dest=$(read_conf DEST_DIR)
    if [ -z "$src" ] || [ -z "$dest" ]; then log ERROR "SRC_DIR/DEST_DIR kosong di config"; exit 6; fi

    log INFO "[1/4] Monitoring"
    for svc in "${SERVICES[@]}"; do args+=(-s "$svc"); done
    "$DIR/monitor.sh" -p "$dest" -m "$MAX_PERCENT" "${args[@]}"
    rc=$?
    if [ "$rc" -ne 0 ]; then
        log ERROR "Backup DITOLAK karena monitoring gagal (kode monitor: $rc)"
        exit 12
    fi

    log INFO "[2/4] Backup dan kirim SFTP"
    "$DIR/backup.sh" -c "$CONFIG" -r
    rc=$?
    if [ "$rc" -ne 0 ]; then log ERROR "backup.sh gagal (exit $rc)"; exit "$rc"; fi

    archive=$(ls -t "$dest"/*.tar.gz 2>/dev/null | head -n 1)
    if [ -z "$archive" ]; then log ERROR "Arsip hasil backup tidak ditemukan"; exit 13; fi

    log INFO "[3/4] Restore ke folder sementara"
    tmp=$(mktemp -d)
    "$DIR/restore.sh" -a "$archive" -t "$tmp" -s "$src"
    rc=$?
    rm -rf "$tmp"
    if [ "$rc" -ne 0 ]; then log ERROR "Restore/verifikasi gagal (exit $rc)"; exit 13; fi

    log INFO "[4/4] Pipeline selesai: monitoring, backup, kirim, restore, verifikasi semuanya OK"
    exit 0
}

main "$@"
