FROM ubuntu:24.04

RUN apt-get update \
 && apt-get install -y --no-install-recommends openssh-server \
 && rm -rf /var/lib/apt/lists/*

RUN useradd -M -d /home/backupuser -s /usr/sbin/nologin backupuser \
 && usermod -p '*' backupuser \
 && mkdir -p /home/backupuser/incoming /run/sshd \
 && chown root:backupuser /home/backupuser && chmod 750 /home/backupuser \
 && chown backupuser:backupuser /home/backupuser/incoming \
 && chmod 700 /home/backupuser/incoming

COPY sshd_config /etc/ssh/sshd_config
COPY entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod 755 /usr/local/bin/entrypoint.sh

EXPOSE 22
ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
