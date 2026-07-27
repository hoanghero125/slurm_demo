#!/bin/bash
# entrypoint.sh <role>   role = dbd | ctld | node | login
set -euo pipefail
ROLE="${1:?cần role: dbd|ctld|node|login}"
log() { printf '[entrypoint:%s] %s\n' "$ROLE" "$*"; }

# ---------------------------------------------------------------- munge
mkdir -p /run/munge && chown munge:munge /run/munge
runuser -u munge -- /usr/sbin/munged --force
for i in $(seq 1 10); do
    munge -n 2>/dev/null | unmunge >/dev/null 2>&1 && break
    [ "$i" = 10 ] && { log "LỖI: munge không hoạt động"; exit 1; }
    sleep 1
done
log "munge OK"

# ---------------------------------------------------------------- helper
wait_for() {  # wait_for <host> <port> <mô tả>
    for _ in $(seq 1 60); do
        nc -z "$1" "$2" 2>/dev/null && { log "$3 sẵn sàng"; return 0; }
        sleep 2
    done
    log "LỖI: hết thời gian chờ $3 ($1:$2)"
    return 1
}

case "$ROLE" in
  dbd)
      wait_for mysql 3306 "MariaDB"
      # slurmdbd.conf BẮT BUỘC 0600 và thuộc SlurmUser, nếu không slurmdbd từ chối khởi động.
      # Copy từ bản mount read-only sang để không đụng file trên máy host.
      install -o slurm -g slurm -m 0600 /etc/slurm-src/slurmdbd.conf /etc/slurm/slurmdbd.conf
      log "đã cài slurmdbd.conf (0600, slurm:slurm)"
      exec slurmdbd -D -vv
      ;;

  ctld)
      wait_for slurmdbd 6819 "slurmdbd"
      install -d -o slurm -g slurm /var/spool/slurmctld
      exec slurmctld -D -vv
      ;;

  node)
      # GPU GIẢ: device thật với major 195 (major của nvidia) để SLURM lấy được
      # major/minor và set CUDA_VISIBLE_DEVICES. Không chạy được CUDA.
      for i in 0 1; do
          if [ ! -e "/dev/fakegpu$i" ]; then
              mknod "/dev/fakegpu$i" c 195 "$i" 2>/dev/null \
                  || log "CẢNH BÁO: không tạo được /dev/fakegpu$i — thiếu privileged: true?"
          fi
      done
      install -d -o slurm -g slurm /var/spool/slurmd
      wait_for slurmctld 6817 "slurmctld"
      exec slurmd -D -vv
      ;;

  login)
      wait_for slurmctld 6817 "slurmctld"
      log "node đăng nhập sẵn sàng"
      exec sleep infinity
      ;;

  *)  log "LỖI: role không hợp lệ: $ROLE"; exit 1 ;;
esac
