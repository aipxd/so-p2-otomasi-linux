# Cleanup dan Rollback P15

## Cleanup container (sudah dijalankan, bukti di evidence/p15/cleanup_p15.txt)
    ./docker/run_container.sh stop
    docker rm sftp-backup
    docker volume rm backup-data backup-hostkeys
    docker network rm backup-net
    docker rmi backup-sftp:1.0
    ssh-keygen -R "[127.0.0.1]:2222"
    rm -rf ~/p15-keys

## Rollback konfigurasi ke P12
    cp ~/backup.conf.p12.bak config/backup.conf

## Rollback kode ke P12 (riwayat commit tidak dihapus)
    git checkout P2-CHECKPOINT-P12-v01 -- backup.sh config/backup.conf.example
    git commit -m "revert: kembali ke versi P12"

## Catatan
- Data uji hanya di volume backup-data. Menghapus volume menghapus arsip uji di container.
- Server SFTP host dari P12 (user backupuser di host) tidak disentuh.
