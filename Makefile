# Tiện ích cho cụm SLURM demo chạy bằng Docker.
# Trên cụm SLURM thật thì không cần Makefile này — chỉ dùng `make verify`.

DC      := docker compose -f setup/docker/docker-compose.yml
SHELL   := /bin/bash
.DEFAULT_GOAL := help

.PHONY: help conf build up down shell verify clean logs status reset

help:  ## Hiện danh sách lệnh
	@grep -E '^[a-z-]+:.*?## ' $(MAKEFILE_LIST) \
	 | awk 'BEGIN{FS=":.*?## "}{printf "  \033[36m%-10s\033[0m %s\n", $$1, $$2}'

conf:  ## Sinh slurm.conf từ tài nguyên máy thật (chạy trước build)
	@cpus=$$(nproc); mem=$$(free -m | awk '/Mem:/{print $$2}'); \
	 nc=$$((cpus/2)); [ $$nc -lt 2 ] && nc=2; \
	 nm=$$((mem/3));  [ $$nm -lt 1500 ] && nm=1500; \
	 sed -e "s/__CPUS__/$$nc/" -e "s/__MEM__/$$nm/" \
	     setup/docker/conf/slurm.conf.template > setup/docker/conf/slurm.conf; \
	 echo "Đã sinh setup/docker/conf/slurm.conf:"; \
	 grep NodeName setup/docker/conf/slurm.conf

build: conf  ## Build image cụm
	$(DC) build

up: conf  ## Khởi động cụm rồi đăng ký với accounting
	$(DC) up -d
	@echo "Chờ các service khởi động..."; sleep 45
	@$(DC) ps
	@docker exec slurmctld sacctmgr -i add cluster demo 2>&1 | tail -1 || true
	@$(DC) restart slurmdbd slurmctld >/dev/null; sleep 20
	@docker exec slurmctld scontrol update nodename=c1,c2 state=resume 2>/dev/null || true
	@docker exec slurmctld sinfo

status:  ## Trạng thái container và node
	@$(DC) ps
	@docker exec slurmctld sinfo 2>/dev/null || echo "slurmctld chưa sẵn sàng"

shell:  ## Vào cụm để demo (đây là lệnh bạn dùng khi trình bày)
	docker exec -it -u demo -w /home/demo/slurm-demo slurmctld bash

verify:  ## Kiểm tra sẵn sàng, sinh READINESS.md (8-12 phút)
	docker exec -u demo -w /home/demo/slurm-demo slurmctld bash setup/verify.sh

logs:  ## Log của slurmctld và các node
	$(DC) logs --tail=40 slurmctld c1 c2

clean:  ## Xoá output của job, giữ cụm
	rm -f logs/*.out logs/*.err results/*.json READINESS.md
	@echo "Đã dọn logs/ và results/"

down:  ## Dừng cụm, giữ dữ liệu
	$(DC) down

reset:  ## Xoá sạch cụm kể cả database
	$(DC) down -v
