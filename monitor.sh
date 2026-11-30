#!/usr/bin/env bash
# monitor.sh - Pemeriksaan layanan dan kapasitas disk sebelum backup
# Pemakaian: monitor.sh [-p path_disk] [-m batas_persen] [-s layanan]... [-l file_log]
# Exit: 0 sehat | 1 parameter salah | 10 layanan mati | 11 disk melebihi batas
set -u

CHECK_PATH="/"
MAX_PERCENT=90
SERVICES=()
LOG_FILE="${LOG_FILE:-}"

log() {
    local level="$1"; shift
    local line
    line="[$(date '+%Y-%m-%d %H:%M:%S')] [$level] $*"
    echo "$line"
    if [ -n "$LOG_FILE" ]; then echo "$line" >>"$LOG_FILE"; fi
    return 0
}

usage() {
    cat <<EOF
Pemakaian: $0 [-p path_disk] [-m batas_persen] [-s layanan]... [-l file_log]
  -p  path yang diperiksa kapasitasnya (bawaan: /)
  -m  batas pemakaian disk dalam persen, 1-100 (bawaan: 90)
  -s  nama layanan systemd, boleh diulang (bawaan: ssh)
  -l  file log tambahan
Exit: 0 sehat, 1 parameter salah, 10 layanan mati, 11 disk melebihi batas
EOF
}

parse_args() {
    local opt
    while getopts "p:m:s:l:h" opt; do
        case "$opt" in
            p) CHECK_PATH="$OPTARG" ;;
            m) MAX_PERCENT="$OPTARG" ;;
            s) SERVICES+=("$OPTARG") ;;
            l) LOG_FILE="$OPTARG" ;;
            h) usage; exit 0 ;;
            *) usage; exit 1 ;;
        esac
    done
    if [ "${#SERVICES[@]}" -eq 0 ]; then SERVICES=("ssh"); fi
}

validate_input() {
    local svc
    if ! [[ "$MAX_PERCENT" =~ ^[0-9]+$ ]] || [ "$MAX_PERCENT" -lt 1 ] || [ "$MAX_PERCENT" -gt 100 ]; then
        log ERROR "Batas persen tidak valid: $MAX_PERCENT (harus 1-100)"
        exit 1
    fi
    if [ ! -d "$CHECK_PATH" ]; then
        log ERROR "Path disk bukan folder: $CHECK_PATH"
        exit 1
    fi
    for svc in "${SERVICES[@]}"; do
        if ! [[ "$svc" =~ ^[a-zA-Z0-9@._-]+$ ]]; then
            log ERROR "Nama layanan tidak valid: $svc"
            exit 1
        fi
    done
    command -v systemctl >/dev/null 2>&1 || { log ERROR "systemctl tidak ditemukan"; exit 1; }
    command -v df >/dev/null 2>&1 || { log ERROR "df tidak ditemukan"; exit 1; }
}

check_service() {
    local svc down=0
    for svc in "${SERVICES[@]}"; do
        if systemctl is-active --quiet "$svc"; then
            log INFO "Layanan $svc: aktif"
        else
            log ERROR "Layanan $svc: TIDAK aktif"
            down=1
        fi
    done
    return "$down"
}

check_disk() {
    local used
    used=$(df --output=pcent "$CHECK_PATH" 2>/dev/null | tail -n 1 | tr -dc '0-9')
    if [ -z "$used" ]; then
        log ERROR "Gagal membaca kapasitas disk untuk $CHECK_PATH"
        return 1
    fi
    if [ "$used" -gt "$MAX_PERCENT" ]; then
        log ERROR "Disk $CHECK_PATH terpakai ${used}% (batas ${MAX_PERCENT}%)"
        return 1
    fi
    log INFO "Disk $CHECK_PATH terpakai ${used}% (batas ${MAX_PERCENT}%): OK"
    return 0
}

main() {
    local svc_rc=0 disk_rc=0
    parse_args "$@"
    validate_input
    log INFO "Monitoring dimulai (path=$CHECK_PATH, batas=${MAX_PERCENT}%, layanan=${SERVICES[*]})"
    check_service || svc_rc=1
    check_disk || disk_rc=1
    if [ "$svc_rc" -ne 0 ]; then log ERROR "Monitoring GAGAL: layanan mati"; exit 10; fi
    if [ "$disk_rc" -ne 0 ]; then log ERROR "Monitoring GAGAL: disk melebihi batas"; exit 11; fi
    log INFO "Monitoring OK: sistem sehat"
    exit 0
}

main "$@"
