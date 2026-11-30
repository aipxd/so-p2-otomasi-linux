#!/usr/bin/env bash
# restore.sh - Memulihkan arsip tar.gz lalu memverifikasi hasilnya
# Pemakaian: restore.sh -a arsip.tar.gz -t folder_tujuan [-s folder_sumber_asli] [-l file_log]
# Exit: 0 sukses | 1 parameter salah | 2 arsip bermasalah | 3 folder tujuan bermasalah
#       4 ekstraksi gagal | 5 verifikasi gagal
set -u

ARCHIVE=""
TARGET=""
SOURCE=""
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
Pemakaian: $0 -a arsip.tar.gz -t folder_tujuan [-s folder_sumber_asli] [-l file_log]
  -a  arsip backup (.tar.gz)
  -t  folder tujuan restore (harus kosong atau belum ada)
  -s  folder sumber asli, untuk dibandingkan isinya (opsional)
  -l  file log tambahan
Exit: 0 sukses, 1 parameter salah, 2 arsip bermasalah, 3 tujuan bermasalah,
      4 ekstraksi gagal, 5 verifikasi gagal
EOF
}

parse_args() {
    local opt
    while getopts "a:t:s:l:h" opt; do
        case "$opt" in
            a) ARCHIVE="$OPTARG" ;;
            t) TARGET="$OPTARG" ;;
            s) SOURCE="$OPTARG" ;;
            l) LOG_FILE="$OPTARG" ;;
            h) usage; exit 0 ;;
            *) usage; exit 1 ;;
        esac
    done
}

validate_input() {
    if [ -z "$ARCHIVE" ] || [ -z "$TARGET" ]; then
        log ERROR "Opsi -a dan -t wajib diisi"; usage; exit 1
    fi
    if [ -n "$SOURCE" ] && [ ! -d "$SOURCE" ]; then
        log ERROR "Folder sumber tidak ada: $SOURCE"; exit 1
    fi
    if [ ! -f "$ARCHIVE" ] || [ ! -r "$ARCHIVE" ]; then
        log ERROR "Arsip tidak ada atau tidak bisa dibaca: $ARCHIVE"; exit 2
    fi
    if [ -e "$TARGET" ]; then
        if [ ! -d "$TARGET" ] || [ ! -w "$TARGET" ]; then
            log ERROR "Folder tujuan bukan folder atau tidak bisa ditulis: $TARGET"; exit 3
        fi
        if [ -n "$(ls -A "$TARGET")" ]; then
            log ERROR "Folder tujuan tidak kosong: $TARGET"; exit 3
        fi
    else
        mkdir -p "$TARGET" || { log ERROR "Gagal membuat folder tujuan: $TARGET"; exit 3; }
    fi
    log INFO "Validasi input OK (arsip=$ARCHIVE, tujuan=$TARGET)"
}

check_archive() {
    if ! tar -tzf "$ARCHIVE" >/dev/null 2>&1; then
        log ERROR "Arsip rusak atau bukan tar.gz yang valid"; exit 2
    fi
    if tar -tzf "$ARCHIVE" | grep -Eq '(^|/)\.\.(/|$)'; then
        log ERROR "Arsip memuat path berbahaya (..)"; exit 2
    fi
    log INFO "Arsip valid"
}

extract_archive() {
    if ! tar -xzf "$ARCHIVE" -C "$TARGET" --no-same-owner 2>/dev/null; then
        log ERROR "Ekstraksi gagal"; exit 4
    fi
    log INFO "Ekstraksi selesai ke $TARGET"
}

verify_restore() {
    local expected actual root base
    expected=$(tar -tzf "$ARCHIVE" | grep -vc '/$' || true)
    actual=$(find "$TARGET" ! -type d | wc -l)
    if [ "$expected" -ne "$actual" ]; then
        log ERROR "Jumlah file beda (arsip=$expected, hasil=$actual)"; exit 5
    fi
    log INFO "Jumlah file cocok ($actual file)"
    if [ -n "$SOURCE" ]; then
        base=$(basename "$SOURCE")
        root="$TARGET"
        if [ -d "$TARGET/$base" ]; then root="$TARGET/$base"; fi
        if diff -r "$SOURCE" "$root" >/dev/null 2>&1; then
            log INFO "Isi hasil restore sama dengan sumber (diff -r)"
        else
            log ERROR "Isi hasil restore BEDA dengan sumber"; exit 5
        fi
    fi
}

main() {
    parse_args "$@"
    log INFO "Restore dimulai"
    validate_input
    check_archive
    extract_archive
    verify_restore
    log INFO "Restore dan verifikasi OK"
    exit 0
}

main "$@"
