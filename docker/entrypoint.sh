#!/bin/sh
# Menyiapkan host key (persisten di volume) dan authorized_keys, lalu menjalankan sshd
set -eu
mkdir -p /run/sshd /etc/ssh/hostkeys /etc/ssh/authorized_keys
if [ ! -f /etc/ssh/hostkeys/ssh_host_ed25519_key ]; then
    ssh-keygen -q -t ed25519 -N "" -f /etc/ssh/hostkeys/ssh_host_ed25519_key
    echo "Host key baru dibuat"
fi
if [ ! -f /keys/authorized_keys ]; then
    echo "ERROR: /keys/authorized_keys tidak ada (mount folder kunci)" >&2
    exit 1
fi
install -o root -g root -m 644 /keys/authorized_keys /etc/ssh/authorized_keys/backupuser
echo "sshd siap dijalankan"
exec /usr/sbin/sshd -D -e -f /etc/ssh/sshd_config
