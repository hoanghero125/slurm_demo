# Cụm SLURM tối giản để demo. KHÔNG dùng cho production.
FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive
ENV LANG=C.UTF-8

RUN apt-get update && apt-get install -y --no-install-recommends \
        slurm-wlm slurm-client slurmdbd munge \
        mariadb-client \
        python3 \
        procps iproute2 iputils-ping netcat-openbsd util-linux \
        tini ca-certificates vim less \
    && rm -rf /var/lib/apt/lists/*

# Gói slurm-wlm tạo user 'slurm'. Nếu không, fail ngay tại build thay vì lúc chạy.
RUN id slurm >/dev/null 2>&1 || { echo "LỖI BUILD: gói không tạo user 'slurm'"; exit 1; }

# User demo phải có UID giống nhau ở MỌI container, nếu không job sẽ lỗi quyền.
RUN groupadd -g 1500 demo && useradd -u 1500 -g 1500 -m -s /bin/bash demo

# munge.key sinh một lần tại build-time => mọi container dùng chung khoá.
RUN ( mungekey -c -k /etc/munge/munge.key -f 2>/dev/null \
      || dd if=/dev/urandom of=/etc/munge/munge.key bs=1024 count=1 2>/dev/null ) \
    && chown munge:munge /etc/munge/munge.key \
    && chmod 0400 /etc/munge/munge.key

RUN install -d -o slurm -g slurm /var/spool/slurmctld /var/spool/slurmd /var/log/slurm \
    && install -d -o munge -g munge /run/munge \
    && install -d /etc/slurm /etc/slurm-src

COPY entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod 0755 /usr/local/bin/entrypoint.sh

ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/entrypoint.sh"]
