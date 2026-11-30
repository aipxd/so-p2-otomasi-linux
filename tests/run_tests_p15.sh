#!/usr/bin/env bash
# tests/run_tests_p15.sh - Tes P15: monitoring, restore, container, integrasi
# Syarat: container sftp-backup sedang berjalan (docker/run_container.sh start)
set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KEY="${SSH_KEY:-$HOME/.ssh/backup_key}"
HOST=127.0.0.1
PORT=2222
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
PASS=0
FAIL=0

cek() { # id deskripsi harapan aktual
    if [ "$3" = "$4" ]; then
        echo "[PASS] [$1] $2 (exit $4)"; PASS=$((PASS+1))
    else
        echo "[FAIL] [$1] $2 (harapan $3, aktual $4)"; FAIL=$((FAIL+1))
    fi
}

cek_bool() { # id deskripsi status(0=benar)
    if [ "$3" -eq 0 ]; then
        echo "[PASS] [$1] $2"; PASS=$((PASS+1))
    else
        echo "[FAIL] [$1] $2"; FAIL=$((FAIL+1))
    fi
}

buat_config() { # file src dest key
    cat >"$1" <<EOF
SRC_DIR=$2
DEST_DIR=$3
REMOTE_HOST=$HOST
REMOTE_USER=backupuser
REMOTE_DIR=/incoming
REMOTE_PORT=$PORT
SSH_KEY=$4
EOF
    chmod 600 "$1"
}

sftp_cmd() { # perintah sftp
    sftp -b - -i "$KEY" -o IdentitiesOnly=yes -o BatchMode=yes \
        -o StrictHostKeyChecking=accept-new -o ConnectTimeout=10 \
        -P "$PORT" "backupuser@$HOST" <<<"$1"
}

daftar_remote() {
    sftp_cmd "ls -1 /incoming" 2>/dev/null | sed 's#.*/##' | grep '\.tar\.gz$' | sort
}

tunggu_sftp() {
    local i
    for i in $(seq 1 20); do
        sftp_cmd "ls /incoming" >/dev/null 2>&1 && return 0
        sleep 1
    done
    return 1
}

if ! tunggu_sftp; then
    echo "Container SFTP tidak terjangkau di $HOST:$PORT. Jalankan: ./docker/run_container.sh start"
    exit 2
fi

# Data uji
mkdir -p "$WORK/data" "$WORK/hasil"
echo "isi satu" >"$WORK/data/a.txt"
echo "isi dua" >"$WORK/data/b.txt"
head -c 2048 /dev/urandom >"$WORK/data/acak.bin"
buat_config "$WORK/ok.conf" "$WORK/data" "$WORK/hasil" "$KEY"
CFG="$WORK/ok.conf"

echo "===== MONITORING ====="
"$ROOT/monitor.sh" -p /tmp -m 99 -s ssh >"$WORK/m01.log" 2>&1; cek M01 "POSITIF: layanan aktif dan disk di bawah batas" 0 $?
"$ROOT/monitor.sh" -p /tmp -m 99 -s layanan-tidak-ada >"$WORK/m02.log" 2>&1; cek M02 "NEGATIF: layanan tidak aktif" 10 $?
"$ROOT/monitor.sh" -p /tmp -m 1 -s ssh >"$WORK/m03.log" 2>&1; cek M03 "NEGATIF: disk melebihi batas" 11 $?
"$ROOT/monitor.sh" -p /tmp -m abc -s ssh >"$WORK/m04.log" 2>&1; cek M04 "NEGATIF: parameter batas tidak valid" 1 $?

echo "===== BACKUP + RESTORE ====="
"$ROOT/run_pipeline.sh" -c "$CFG" -m 99 -s ssh >"$WORK/i01.log" 2>&1; cek I01 "POSITIF INTEGRASI: monitor, backup, kirim, restore, verifikasi" 0 $?
ARSIP=$(ls -t "$WORK"/hasil/*.tar.gz 2>/dev/null | head -n 1)
NAMA=$(basename "$ARSIP")

"$ROOT/restore.sh" -a "$ARSIP" -t "$WORK/r1" -s "$WORK/data" >"$WORK/r01.log" 2>&1; cek R01 "POSITIF: restore dan diff sama dengan sumber" 0 $?
head -c 100 "$ARSIP" >"$WORK/rusak.tar.gz"
"$ROOT/restore.sh" -a "$WORK/rusak.tar.gz" -t "$WORK/r2" >"$WORK/r02.log" 2>&1; cek R02 "NEGATIF: arsip rusak" 2 $?
"$ROOT/restore.sh" -a "$WORK/tidak-ada.tar.gz" -t "$WORK/r3" >"$WORK/r03.log" 2>&1; cek R03 "NEGATIF: arsip tidak ada" 2 $?
echo "diubah setelah backup" >>"$WORK/data/a.txt"
"$ROOT/restore.sh" -a "$ARSIP" -t "$WORK/r4" -s "$WORK/data" >"$WORK/r04.log" 2>&1; cek R04 "NEGATIF: isi hasil restore beda dengan sumber" 5 $?
echo "isi satu" >"$WORK/data/a.txt"

echo "===== INTEGRASI: MONITORING MENOLAK BACKUP + RECOVERY ====="
sleep 2
SEBELUM=$(ls "$WORK"/hasil/*.tar.gz | wc -l)
"$ROOT/run_pipeline.sh" -c "$CFG" -m 99 -s layanan-tidak-ada >"$WORK/i02.log" 2>&1; cek I02 "NEGATIF INTEGRASI: layanan mati, backup ditolak" 12 $?
SESUDAH=$(ls "$WORK"/hasil/*.tar.gz | wc -l)
[ "$SEBELUM" -eq "$SESUDAH" ]; cek_bool I02b "Tidak ada arsip baru saat backup ditolak" $?
sleep 2
"$ROOT/run_pipeline.sh" -c "$CFG" -m 99 -s ssh >"$WORK/i03.log" 2>&1; cek I03 "RECOVERY: layanan normal, pipeline berhasil lagi" 0 $?

echo "===== AKSES KE CONTAINER ====="
ssh-keygen -q -t ed25519 -N "" -f "$WORK/kunci_salah"
buat_config "$WORK/salah.conf" "$WORK/data" "$WORK/hasil" "$WORK/kunci_salah"
sleep 2
"$ROOT/backup.sh" -c "$WORK/salah.conf" -r >"$WORK/a01.log" 2>&1; cek A01 "NEGATIF: kunci tidak terdaftar di container" 8 $?

ssh -p "$PORT" -o BatchMode=yes -o PubkeyAuthentication=no -o PreferredAuthentications=password \
    -o StrictHostKeyChecking=accept-new "backupuser@$HOST" true >"$WORK/a02.log" 2>&1
RC=$?
[ "$RC" -ne 0 ] && grep -q "Permission denied" "$WORK/a02.log"; cek_bool A02 "NEGATIF: login password ditolak (exit $RC)" $?

ssh -p "$PORT" -i "$KEY" -o IdentitiesOnly=yes -o BatchMode=yes -o StrictHostKeyChecking=accept-new \
    "backupuser@$HOST" id >"$WORK/a03.log" 2>&1
RC=$?
[ "$RC" -ne 0 ] && grep -q "sftp connections only" "$WORK/a03.log"; cek_bool A03 "NEGATIF: perintah shell ditolak, hanya sftp (exit $RC)" $?

sftp_cmd "get /etc/passwd $WORK/passwd_uji" >"$WORK/a04.log" 2>&1
[ ! -f "$WORK/passwd_uji" ]; cek_bool A04 "NEGATIF: file di luar chroot tidak bisa diambil" $?

echo "===== PERSISTENSI ====="
SEBELUM_R=$(daftar_remote)
[ -n "$SEBELUM_R" ] && echo "$SEBELUM_R" | grep -q "$NAMA"; cek_bool P01 "Arsip ada di container sebelum dibuat ulang" $?
"$ROOT/docker/run_container.sh" recreate >"$WORK/p02.log" 2>&1; cek P02 "Container dibuat ulang" 0 $?
tunggu_sftp; cek_bool P03 "SFTP kembali terjangkau (host key tetap, tanpa peringatan)" $?
SESUDAH_R=$(daftar_remote)
[ "$SEBELUM_R" = "$SESUDAH_R" ]; cek_bool P04 "Daftar arsip sama persis setelah container dibuat ulang" $?
sftp_cmd "get /incoming/$NAMA $WORK/unduh.tar.gz" >"$WORK/p05.log" 2>&1
"$ROOT/restore.sh" -a "$WORK/unduh.tar.gz" -t "$WORK/r5" >"$WORK/p05b.log" 2>&1; cek P05 "Restore dari arsip yang bertahan di container" 0 $?

echo "===== RESOURCE LIMIT ====="
INFO=$(docker inspect sftp-backup --format '{{.HostConfig.NanoCpus}} {{.HostConfig.Memory}} {{.HostConfig.Privileged}}')
[ "$INFO" = "500000000 268435456 false" ]; cek_bool L01 "CPU 0.5, memori 256m, tidak privileged ($INFO)" $?
docker inspect sftp-backup --format '{{range .Mounts}}{{.Source}} {{end}}' | grep -q docker.sock
[ $? -ne 0 ]; cek_bool L02 "docker.sock tidak dipasang ke container" $?

echo
echo "RINGKASAN: $PASS cek lulus, $FAIL cek gagal"
[ "$FAIL" -eq 0 ]
