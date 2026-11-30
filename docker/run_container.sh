#!/usr/bin/env bash
# run_container.sh - Mengelola container SFTP backup
# Pemakaian: run_container.sh {start|stop|recreate}
set -euo pipefail

NAME="sftp-backup"
IMAGE="backup-sftp:1.0"
NET="backup-net"
KEYS_DIR="${KEYS_DIR:-$HOME/p15-keys}"
PORT="${PORT:-2222}"

start() {
    [ -f "$KEYS_DIR/authorized_keys" ] || { echo "ERROR: $KEYS_DIR/authorized_keys tidak ada"; exit 1; }
    docker network inspect "$NET" >/dev/null 2>&1 || docker network create "$NET" >/dev/null
    docker run -d --name "$NAME" --network "$NET" \
        --cpus 0.5 --memory 256m \
        -p "127.0.0.1:${PORT}:22" \
        -v backup-data:/home/backupuser/incoming \
        -v backup-hostkeys:/etc/ssh/hostkeys \
        -v "$KEYS_DIR":/keys:ro \
        "$IMAGE"
}

stop() {
    docker stop "$NAME"
}

recreate() {
    docker rm -f "$NAME" >/dev/null 2>&1 || true
    start
}

case "${1:-}" in
    start) start ;;
    stop) stop ;;
    recreate) recreate ;;
    *) echo "Pemakaian: $0 {start|stop|recreate}"; exit 1 ;;
esac
