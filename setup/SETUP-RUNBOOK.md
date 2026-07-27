# SETUP-RUNBOOK.md — hướng dẫn dành cho Claude Code

> **Đối tượng đọc: agent, không phải người.** Tài liệu này để một agent đọc rồi
> tự thực thi, dựng môi trường sẵn sàng cho buổi demo SLURM.
> Người dùng chỉ cần đọc `READINESS.md` do bạn sinh ra ở cuối.

---

## 0. Quy tắc thực thi — đọc trước khi làm bất cứ gì

1. **Không bỏ qua cổng kiểm tra (GATE).** Mỗi bước có mục `GATE:` với lệnh và
   kết quả mong đợi. Chạy đúng lệnh đó. Nếu không khớp, xử lý theo mục
   `NẾU HỎNG:` — không đi tiếp rồi hy vọng nó tự ổn.
2. **Mọi bước phải idempotent.** Người dùng có thể chạy lại runbook này nhiều
   lần. Kiểm tra trước khi tạo; không nhân đôi cấu hình.
3. **Không sửa file trong `scripts/` trừ khi runbook nói rõ.** Chúng khớp từng
   dòng với lời dẫn trong `KICH-BAN.md`. Sửa script = sai kịch bản.
4. **Không tự ý cài GPU driver, không sudo apt upgrade, không đụng cấu hình
   SLURM đang chạy trên cụm thật.** Nếu phát hiện đây là cụm production của tổ
   chức, chuyển sang Nhánh A (chỉ kiểm tra, không cài gì).
5. **Ghi nhật ký.** Mọi lệnh và kết quả gom vào `setup/setup.log`.
6. **Kết thúc bắt buộc:** chạy `bash setup/verify.sh` và báo cáo cho người dùng
   nội dung `READINESS.md` cùng danh sách việc họ phải tự làm.

---

## 1. Phase 1 — Nhận dạng môi trường

Chạy và ghi lại toàn bộ:

```bash
echo "== hệ điều hành ==";        cat /etc/os-release 2>/dev/null | head -3
echo "== tài nguyên ==";          nproc; free -g | head -2; df -h . | tail -1
echo "== slurm có sẵn? ==";       command -v sinfo && sinfo --version
echo "== là cụm thật? ==";        sinfo -h -o "%D %P %T" 2>/dev/null | head
echo "== docker? ==";             command -v docker && docker info 2>/dev/null | grep -i "server version"
echo "== gpu thật? ==";           command -v nvidia-smi && nvidia-smi -L
echo "== quyền sudo? ==";         sudo -n true 2>/dev/null && echo "có" || echo "không"
```

Chọn nhánh theo bảng sau — theo đúng thứ tự ưu tiên:

| Điều kiện | Nhánh | Đi tới |
|---|---|---|
| `sinfo` chạy được **và** trả về ≥1 node | **A — cụm có sẵn** | §2 |
| Có `docker` + `docker compose` | **B — dựng cụm Docker** | §3 |
| Có sudo, là Ubuntu/Debian, không có docker | **C — cài 1 node trực tiếp** | §4 |
| Không thoả điều kiện nào | **D — bế tắc** | §5 |

**Báo cho người dùng nhánh bạn chọn và lý do, trước khi thực thi.** Nếu là Nhánh
B hoặc C (có cài đặt), xin xác nhận trước khi bắt đầu.

---

## 2. Nhánh A — Cụm SLURM đã có sẵn

Không cài gì. Việc của bạn là **kiểm tra và điều chỉnh kịch bản cho khớp cụm**.

### 2.1 Khảo sát

```bash
sinfo -o "%20P %5D %10T %10c %10m %25G %12l"     # %l = giới hạn thời gian
sacctmgr show qos format=Name,MaxWall,MaxTRES 2>/dev/null | head
scontrol show config | grep -Ei "JobRequeue|MaxArraySize|SelectType|GresTypes"
```

Ghi lại 5 con số này, bạn sẽ cần chúng:

| Cần biết | Lấy từ đâu |
|---|---|
| Tên partition mặc định | `sinfo` — có dấu `*` |
| Partition có GPU | cột `%G` khác `(null)` |
| `MaxTime` của partition | cột `%l` |
| `JobRequeue` có bật không | `scontrol show config` |
| `MaxArraySize` | `scontrol show config` |

### 2.2 Điều chỉnh script cho khớp cụm

Thực hiện các sửa đổi sau, **chỉ khi cần**:

- **Partition.** Nếu partition mặc định không phải cái ta muốn, thêm
  `#SBATCH --partition=<tên>` vào từng file trong `scripts/`. Đừng dựa vào mặc định.
- **Cú pháp GPU.** Nếu cụm dùng `--gpus` thay `--gres=gpu:`, sửa `07-gpu-hello.sh`,
  `08-train-ckpt.sh`, `09-ddp.sh`. Nếu cụm yêu cầu chỉ rõ loại (`gpu:a100:1`), thêm vào.
- **Thêm GPU cho Màn 5.** Thêm `#SBATCH --gres=gpu:1` vào `04-sweep.sh`
  (KICH-BAN.md Màn 5 có ghi chú này).
- **Tài khoản tính phí.** Nếu cụm bắt buộc, thêm `#SBATCH --account=<acct>` vào tất cả.
- **`--time` vượt MaxTime.** Giảm xuống dưới giới hạn partition.
- **`MaxArraySize` < 8.** Giảm `--array=1-8%4` cho vừa.

Với mỗi sửa đổi, ghi vào `READINESS.md` một dòng: đã sửa gì, ở file nào, vì sao.

### 2.3 Nếu `JobRequeue=0`

Màn 6 sẽ không chạy được và **đó là màn quan trọng nhất**. Đừng cố sửa cấu hình
cụm. Thay vào đó sửa `scripts/08-train-ckpt.sh`: bỏ `scontrol requeue`, thay bằng
nộp job mới:

```bash
    # scontrol requeue "$SLURM_JOB_ID"      # cụm này tắt requeue
    sbatch "$0"                              # nộp lại chính script này
```

Rồi báo người dùng: Màn 6 vẫn demo được ý tưởng, nhưng JOBID sẽ đổi mỗi lượt và
log nằm ở file khác — cần điều chỉnh lời dẫn ở phần "cùng một file log".

**GATE A:** `bash setup/verify.sh` chạy xong, `READINESS.md` không có mục ❌.
**NẾU HỎNG:** không tự sửa cụm production. Ghi rõ từng lỗi vào `READINESS.md` kèm
màn bị ảnh hưởng, rồi báo người dùng liên hệ admin cụm.

→ Nhảy tới §6.

---

## 3. Nhánh B — Dựng cụm SLURM bằng Docker

Đây là nhánh được khuyến nghị cho seminar: có 2 node compute, có slurmdbd (nên
`sacct`/`seff` chạy được), và có GPU giả.

### 3.1 Kiểm tra điều kiện

```bash
docker compose version        # phải có, không phải docker-compose cũ
nproc                         # cần ≥ 4
free -g | awk '/Mem:/{print $2}'   # cần ≥ 8 GB
df -h /var/lib/docker | tail -1    # cần ≥ 10 GB trống
```

**NẾU HỎNG:** thiếu tài nguyên → chuyển Nhánh C (1 node nhẹ hơn). Không có
`docker compose` (chỉ có `docker-compose` v1) → dùng lệnh `docker-compose` thay thế
ở mọi bước bên dưới.

### 3.2 Sinh `slurm.conf` từ tài nguyên máy thật

Đây là bước hay hỏng nhất. Nếu `CPUs` khai trong `slurm.conf` **lớn hơn** số core
container thấy được, SLURM sẽ đánh node là `INVAL`/`DRAIN` và mọi thứ dừng.

```bash
cd setup/docker
HOST_CPUS=$(nproc)
HOST_MEM_MB=$(free -m | awk '/Mem:/{print $2}')

# 2 node compute chia nhau tài nguyên máy, chừa lại phần cho hệ thống
NODE_CPUS=$(( HOST_CPUS / 2 )); [ "$NODE_CPUS" -lt 2 ] && NODE_CPUS=2
NODE_MEM=$(( HOST_MEM_MB / 3 ));  [ "$NODE_MEM" -lt 1500 ] && NODE_MEM=1500

sed -e "s/__CPUS__/$NODE_CPUS/" -e "s/__MEM__/$NODE_MEM/" \
    conf/slurm.conf.template > conf/slurm.conf

echo "Đã sinh: NodeName c[1-2] CPUs=$NODE_CPUS RealMemory=$NODE_MEM"
grep NodeName conf/slurm.conf
```

**GATE 3.2:** `conf/slurm.conf` tồn tại và dòng `NodeName` không còn chuỗi `__`.

### 3.3 Build và khởi động

```bash
docker compose build 2>&1 | tail -20
docker compose up -d
sleep 45                       # mysql → slurmdbd → slurmctld → slurmd, theo thứ tự
docker compose ps
```

**GATE 3.3:** cả 5 service (`mysql`, `slurmdbd`, `slurmctld`, `c1`, `c2`) ở trạng
thái `Up`.

**NẾU HỎNG:**
```bash
docker compose logs slurmdbd | tail -30     # thường là chưa kết nối được mysql
docker compose logs slurmctld | tail -30
docker compose logs c1 | tail -30
```
| Triệu chứng trong log | Nguyên nhân | Cách sửa |
|---|---|---|
| `Access denied for user 'slurm'` | mysql chưa init xong | `docker compose restart slurmdbd`, chờ 30s |
| `Munge decode failed` | khoá munge lệch giữa container | `docker compose down -v && docker compose build --no-cache && docker compose up -d` |
| `Node c1 has low socket*core count` | `CPUs` khai quá cao | làm lại §3.2 với số nhỏ hơn, rồi `docker compose restart` |
| `mknod: Operation not permitted` | thiếu `privileged: true` | kiểm tra `docker-compose.yml`, service `c1`/`c2` |

### 3.4 Đăng ký cluster với accounting

```bash
docker exec slurmctld sacctmgr -i add cluster demo 2>&1 | tail -2
docker compose restart slurmdbd slurmctld
sleep 20
docker exec slurmctld sacctmgr show cluster format=Cluster,ControlHost
```

Thông báo "already exists" là bình thường khi chạy lại — bỏ qua.

**GATE 3.4:** `sacctmgr show cluster` liệt kê `demo` với ControlHost khác rỗng.

### 3.5 Đưa node vào trạng thái sẵn sàng

```bash
docker exec slurmctld sinfo
# Nếu node ở idle* / down / drain:
docker exec slurmctld scontrol update nodename=c1,c2 state=resume
sleep 5
docker exec slurmctld sinfo -R          # xem lý do nếu vẫn drain
docker exec slurmctld sinfo
```

**GATE 3.5:** `sinfo` hiển thị `c[1-2]` ở trạng thái `idle`, cả hai partition
`debug` và `gpu` đều `up`.

### 3.6 Kiểm tra GPU giả

```bash
docker exec -u demo slurmctld bash -lc \
  'srun --gres=gpu:1 --time=00:01:00 bash -c "echo CVD=[\$CUDA_VISIBLE_DEVICES]"'
```

**GATE 3.6:** in ra `CVD=[0]` hoặc `CVD=[1]` — tức SLURM có set biến, Màn 3 dạy
được bài học ánh xạ chỉ số.

**NẾU HỎNG (CVD rỗng):** GPU giả cấp phát được nhưng không set biến. Ghi cảnh báo
vào `READINESS.md`: Màn 3 phải dùng `$SLURM_JOB_GPUS` thay `$CUDA_VISIBLE_DEVICES`,
và người trình bày cần nói rõ đây là hạn chế của môi trường giả lập.

**NẾU HỎNG (không xin được gpu):** kiểm tra `GresTypes=gpu` trong `conf/slurm.conf`,
`Gres=gpu:2` trên dòng `NodeName`, và `docker exec c1 ls -l /dev/fakegpu*`.

### 3.7 Vào cụm để demo

Sau khi setup xong, người trình bày sẽ làm việc bên trong container:

```bash
docker exec -it -u demo -w /home/demo/slurm-demo slurmctld bash
```

Ghi **nguyên văn dòng lệnh này** vào `READINESS.md` — đó là cách duy nhất họ vào
đúng chỗ. Thư mục `slurm-demo/` trên máy host được mount vào đó, nên sửa file ở
ngoài có hiệu lực ngay bên trong.

→ Nhảy tới §6.

---

## 4. Nhánh C — Cài 1 node trực tiếp (Ubuntu/Debian)

Nhẹ hơn Nhánh B nhưng **mất `sacct` và `seff`** (không có slurmdbd), và chỉ có
1 node nên Màn 7 kém thuyết phục.

```bash
sudo apt-get update
sudo apt-get install -y slurm-wlm slurm-client munge

sudo mkdir -p /etc/slurm /var/spool/slurmctld /var/spool/slurmd /var/log/slurm
sudo chown -R slurm:slurm /var/spool/slurmctld /var/spool/slurmd /var/log/slurm

# Sinh cấu hình từ tài nguyên máy thật
CPUS=$(nproc)
MEM=$(( $(free -m | awk '/Mem:/{print $2}') * 80 / 100 ))
sudo tee /etc/slurm/slurm.conf >/dev/null <<EOF
ClusterName=demo
SlurmctldHost=$(hostname -s)
SlurmUser=slurm
SlurmdSpoolDir=/var/spool/slurmd
StateSaveLocation=/var/spool/slurmctld
ReturnToService=2
ProctrackType=proctrack/cgroup
TaskPlugin=task/cgroup,task/affinity
SelectType=select/cons_tres
SelectTypeParameters=CR_Core_Memory
SchedulerType=sched/backfill
JobRequeue=1
GresTypes=gpu
AccountingStorageType=accounting_storage/none
JobAcctGatherType=jobacct_gather/cgroup
SlurmctldLogFile=/var/log/slurm/slurmctld.log
SlurmdLogFile=/var/log/slurm/slurmd.log
NodeName=$(hostname -s) CPUs=$CPUS RealMemory=$MEM Gres=gpu:2 State=UNKNOWN
PartitionName=debug Nodes=ALL Default=YES MaxTime=00:30:00 State=UP
PartitionName=gpu   Nodes=ALL              MaxTime=02:00:00 State=UP
EOF

sudo cp "$OLDPWD/setup/docker/conf/cgroup.conf" /etc/slurm/cgroup.conf
sudo cp "$OLDPWD/setup/docker/conf/gres.conf"   /etc/slurm/gres.conf
for i in 0 1; do sudo mknod /dev/fakegpu$i c 195 $i 2>/dev/null || true; done

sudo systemctl enable --now munge slurmctld slurmd
sleep 10
sinfo
```

**GATE 4:** `sinfo` hiển thị node ở trạng thái `idle`.

**NẾU HỎNG:**
```bash
sudo scontrol update nodename=$(hostname -s) state=resume    # nếu drain
sudo journalctl -u slurmd -n 40 --no-pager
sudo journalctl -u slurmctld -n 40 --no-pager
```
Nếu có GPU thật: xoá `/etc/slurm/gres.conf` và thay bằng `AutoDetect=nvml`, sửa
`Gres=gpu:2` cho khớp số GPU thật, rồi `sudo systemctl restart slurmctld slurmd`.

Ghi vào `READINESS.md`: `sacct` và `seff` **không** hoạt động ở nhánh này → cắt
phần cuối Màn 8, dùng `setup/jobstats` chỉ để xem `--format` (sẽ báo lỗi, nên tốt
nhất là bỏ hẳn).

→ Nhảy tới §6.

---

## 5. Nhánh D — Không dựng được môi trường

Đừng cố. Báo người dùng rõ ràng, kèm 3 lựa chọn:

1. Xin tài khoản trên cụm HPC của tổ chức (tốt nhất — Nhánh A).
2. Cài Docker Desktop / Docker Engine rồi chạy lại runbook (Nhánh B).
3. Thuê một VM Ubuntu ≥4 vCPU / 8 GB trong 1 ngày, chạy Nhánh C.

Ghi vào `READINESS.md` những gì đã thử và vì sao thất bại. **Không** giả vờ setup
thành công.

---

## 6. Phase cuối — Xác minh và bàn giao (bắt buộc, mọi nhánh)

### 6.1 Chạy kiểm tra tự động

```bash
cd <thư mục gốc slurm-demo>
bash setup/verify.sh
```

Script này chạy thật từng màn và ghi `READINESS.md`. Mất khoảng **8–12 phút** —
riêng Màn 6 phải chờ chu trình checkpoint → requeue → resume hoàn tất. Đừng ngắt
giữa chừng.

### 6.2 Đọc kết quả

| Ký hiệu | Nghĩa | Việc của bạn |
|---|---|---|
| ✅ | Màn đó chạy được | Không làm gì |
| ⚠️ | Có hạn chế, kịch bản đã có phương án thay thế | Ghi rõ phải điều chỉnh lời dẫn thế nào |
| ❌ | Màn đó hỏng | Sửa theo §2–§4, rồi **chạy lại verify.sh** |

**Ưu tiên xử lý ❌ ở Màn 6 trên hết.** `KICH-BAN.md` ghi rõ đó là màn duy nhất
không được cắt.

### 6.3 Dọn dẹp trước khi bàn giao

```bash
rm -f logs/*.out logs/*.err results/*.json
ls logs results          # chỉ còn .gitkeep
```

Quan trọng: nếu để lại log của lần kiểm tra, người trình bày sẽ `cat` nhầm file
cũ giữa buổi demo và số liệu không khớp với những gì vừa chạy.

### 6.4 Báo cáo cho người dùng

Trình bày đúng 5 mục sau, ngắn gọn:

1. **Nhánh đã dùng** và lý do chọn.
2. **Cách vào môi trường demo** — dòng lệnh chính xác để copy-paste
   (với Nhánh B là lệnh `docker exec` ở §3.7).
3. **Bảng tình trạng từng màn** — trích từ `READINESS.md`.
4. **Các sửa đổi đã thực hiện** trên `scripts/` (nếu có), kèm lý do.
5. **Việc người dùng phải tự làm** — ví dụ: xin quota GPU, xác nhận với admin,
   hoặc quyết định cắt màn nào.

### 6.5 Ba việc còn lại cho người dùng, luôn nhắc

- Chạy thử **toàn bộ** kịch bản một lượt trước buổi seminar ít nhất 1 ngày.
  `verify.sh` chỉ kiểm tra cơ chế, không kiểm tra lời dẫn và nhịp độ.
- Ước lượng thời gian thật cho từng màn. Bảng phút trong `KICH-BAN.md` là dự kiến.
- Chuẩn bị sẵn `logs/` của một lần chạy thành công ở terminal thứ hai, để có cái
  chiếu ngay nếu cụm bận bất thường vào đúng lúc demo.
