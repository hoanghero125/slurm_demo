# SLURM Cheatsheet — cho nhóm ML/AI

Phần A: lệnh cơ bản. Phần B: GPU và huấn luyện dài ngày.

---

# PHẦN A — Lệnh cơ bản

## Xem thông tin

```bash
sinfo                          # partition & node
sinfo -N -l                    # chi tiết từng node
squeue -u $USER                # job của tôi
squeue --start                 # dự đoán khi nào job chạy
scontrol show job <id>         # mọi thứ về 1 job
scontrol show node <node>      # mọi thứ về 1 node
sacct -j <id>                  # lịch sử job đã kết thúc
seff <id>                      # hiệu suất dùng CPU/RAM
```

## Nộp & hủy

```bash
srun <lệnh>                    # chạy đồng bộ, khóa terminal
salloc -c4 --mem=8G            # xin tài nguyên tương tác, rồi srun trong đó
sbatch job.sh                  # nộp job nền
sbatch --wrap="lệnh"           # nộp nhanh không cần file
sbatch --parsable job.sh       # chỉ in JobID (dùng cho script)
scancel <id>                   # hủy job
scancel -u $USER               # hủy tất cả job của tôi
scancel --state=PENDING -u $USER
```

## Tham số #SBATCH hay dùng

```bash
#SBATCH --job-name=ten
#SBATCH --output=logs/%x-%j.out    # %x=tên job, %j=jobid
#SBATCH --error=logs/%x-%j.err
#SBATCH --partition=debug
#SBATCH --time=02:00:00            # D-HH:MM:SS hoặc HH:MM:SS
#SBATCH --nodes=1
#SBATCH --ntasks=1                 # số tiến trình (MPI)
#SBATCH --cpus-per-task=8          # số thread mỗi tiến trình
#SBATCH --mem=16G                  # RAM cho cả job
#SBATCH --mem-per-cpu=2G           # hoặc RAM theo từng CPU
#SBATCH --gres=gpu:1               # xin GPU
#SBATCH --array=1-100%10           # job array, tối đa 10 chạy cùng lúc
#SBATCH --dependency=afterok:1234
#SBATCH --mail-type=END,FAIL
#SBATCH --mail-user=ten@vidu.edu
```

## Biến môi trường trong job

| Biến | Ý nghĩa |
|---|---|
| `SLURM_JOB_ID` | ID của job |
| `SLURM_JOB_NAME` | Tên job |
| `SLURM_CPUS_PER_TASK` | Số CPU được cấp — **truyền vào code của bạn** |
| `SLURM_ARRAY_TASK_ID` | Chỉ số task trong array |
| `SLURM_ARRAY_TASK_COUNT` | Tổng số task trong array |
| `SLURM_SUBMIT_DIR` | Thư mục lúc nộp job |
| `SLURM_NTASKS` | Tổng số task |
| `SLURM_PROCID` | Rank của task hiện tại |

Dùng đúng cách:
```bash
export OMP_NUM_THREADS=$SLURM_CPUS_PER_TASK
python train.py --workers $SLURM_CPUS_PER_TASK
```

## Ký hiệu trong tên file output

`%j` jobid · `%x` tên job · `%A` id gốc của array · `%a` chỉ số task · `%N` tên node

## Đọc trạng thái job

| State | Nghĩa |
|---|---|
| `PD` PENDING | Đang chờ trong hàng đợi |
| `R` RUNNING | Đang chạy |
| `CG` COMPLETING | Đang dọn dẹp |
| `CD` COMPLETED | Xong, exit code 0 |
| `F` FAILED | Xong, exit code khác 0 |
| `TO` TIMEOUT | Vượt `--time`, bị giết |
| `OOM` OUT_OF_MEMORY | Vượt `--mem`, bị giết |
| `CA` CANCELLED | Bị `scancel` |

## Lý do PENDING (cột REASON)

| Reason | Nghĩa |
|---|---|
| `Resources` | Chưa đủ tài nguyên rảnh |
| `Priority` | Job khác đang được ưu tiên hơn |
| `Dependency` | Đang chờ job phụ thuộc |
| `QOSMaxJobsPerUserLimit` | Bạn đã chạm giới hạn số job |
| `ReqNodeNotAvail` | Node yêu cầu đang bảo trì |

## Ba thói quen tốt

1. **Chạy `seff` sau job đầu tiên**, rồi chỉnh `--mem` và `--time` cho sát thực tế.
2. **Đừng bao giờ tính toán nặng trên node đăng nhập.** Dùng `srun` hoặc `salloc`.
3. **Dùng job array thay cho vòng lặp `sbatch`.** Dễ quản lý, dễ chạy lại phần hỏng.

---

# PHẦN B — GPU & ML/AI

## Xin GPU

```bash
#SBATCH --gres=gpu:1              # 1 GPU bất kỳ (cú pháp phổ biến nhất)
#SBATCH --gres=gpu:a100:2         # 2 con A100 cụ thể
#SBATCH --gpus=4                  # cú pháp mới hơn, tổng số GPU
#SBATCH --gpus-per-node=2
#SBATCH --gpus-per-task=1
#SBATCH --constraint=a100|v100    # lọc theo feature của node
```

Xem cụm có GPU gì:
```bash
sinfo -o "%20N %10c %10m %30G %10T"    # cột G = GRES
scontrol show node <node> | grep -i gres
squeue -o "%.8i %.10u %.8T %.20b %R"   # cột b = GRES đã cấp cho mỗi job
```

## Biến môi trường GPU

| Biến | Ý nghĩa |
|---|---|
| `CUDA_VISIBLE_DEVICES` | SLURM tự set. **Đừng bao giờ tự ghi đè.** |
| `SLURM_JOB_GPUS` | Chỉ số GPU vật lý được cấp |
| `LOCAL_RANK` | Do `torchrun` set — chỉ số GPU trong node |
| `SLURM_RESTART_COUNT` | Job này đã được requeue mấy lần |
| `SLURM_NNODES` / `SLURM_JOB_NODELIST` | Số node và danh sách node |

## Ba luật vàng về chỉ số GPU

1. Trong job, GPU của bạn **luôn bắt đầu từ `cuda:0`**, bất kể SLURM cấp GPU vật lý số mấy.
2. Không hardcode `cuda:3`. Dùng `cuda:0` hoặc `LOCAL_RANK`.
3. Không tự `export CUDA_VISIBLE_DEVICES` — sẽ phá ánh xạ của SLURM.

## `--mem` ≠ VRAM

| Lỗi | Ai giới hạn | Cách xử lý |
|---|---|---|
| State `OUT_OF_MEMORY` | SLURM (cgroup), RAM của máy | Tăng `--mem` |
| `CUDA out of memory` | VRAM của GPU, SLURM không can thiệp | Giảm batch size / xin GPU to hơn |

## Checkpoint + requeue cho job dài

```bash
#SBATCH --time=24:00:00
#SBATCH --signal=B:USR1@120       # báo trước 120 giây
#SBATCH --requeue
#SBATCH --open-mode=append

handler() {
    kill -USR1 "$PY_PID"; wait "$PY_PID"
    scontrol requeue "$SLURM_JOB_ID"; exit 0
}
trap handler USR1

python train.py &                 # BẮT BUỘC chạy nền...
PY_PID=$!
wait "$PY_PID"                    # ...rồi wait, nếu không trap không kịp chạy
```

Phía Python:
```python
import signal
_stop = False
def _h(s, f):
    global _stop; _stop = True
signal.signal(signal.SIGUSR1, _h)

for epoch in range(start_epoch, EPOCHS):
    train_one_epoch()
    if _stop:
        save_checkpoint(epoch); sys.exit(0)
```

## Đa GPU với torchrun

```bash
#SBATCH --nodes=2
#SBATCH --ntasks-per-node=1       # 1 task/node, torchrun tự spawn
#SBATCH --gres=gpu:4
#SBATCH --cpus-per-task=32

export MASTER_ADDR=$(scontrol show hostnames "$SLURM_JOB_NODELIST" | head -n1)
export MASTER_PORT=$((20000 + SLURM_JOB_ID % 20000))   # đừng hardcode 29500

srun torchrun --nnodes=$SLURM_NNODES --nproc_per_node=4 \
     --rdzv_backend=c10d --rdzv_endpoint=$MASTER_ADDR:$MASTER_PORT \
     train.py
```

Đừng trộn hai trường phái:
- **A:** `--ntasks-per-node=1` + `torchrun --nproc_per_node=N`
- **B:** `--ntasks-per-node=N` + `srun python train.py` (đọc rank từ `SLURM_PROCID`)

Trộn A và B là nguyên nhân phổ biến nhất của DDP treo im lặng.

## Debug job đang chạy

```bash
srun --jobid=<ID> --overlap --pty nvidia-smi
srun --jobid=<ID> --overlap --pty bash      # shell trong đúng cgroup của job
salloc --gres=gpu:1 --time=1:00:00          # phiên tương tác để thử nghiệm
```
Đừng `ssh` thẳng vào node — bạn sẽ nằm ngoài cgroup và thấy thông tin sai.

## Đo hiệu suất GPU (seff không làm được)

```bash
nvidia-smi --query-gpu=timestamp,utilization.gpu,memory.used \
           --format=csv -l 30 > logs/gpu-$SLURM_JOB_ID.csv &
NVPID=$!
python train.py
kill $NVPID
```

`seff` chỉ đo CPU và RAM. Một job giữ A100 12 tiếng ở mức dùng 4% vẫn được `seff`
chấm điểm tốt.

## Bốn lỗi hay gặp nhất

| Lỗi | Hậu quả | Sửa |
|---|---|---|
| `num_workers=os.cpu_count()` | Đếm toàn bộ core của node, không phải phần được cấp | `int(os.environ["SLURM_CPUS_PER_TASK"])` |
| Đọc dataset từ NFS/Lustre | GPU đói dữ liệu, util 10–30% | Chép sang `$TMPDIR` đầu job |
| Hardcode `MASTER_PORT=29500` | Hai job đụng cổng, treo ở rendezvous | Dẫn xuất từ `SLURM_JOB_ID` |
| Job dài không checkpoint | Hết `--time` là mất trắng | `--signal` + `--requeue` |

## Mẫu chép dữ liệu vào ổ cục bộ

```bash
LOCAL=${TMPDIR:-/tmp}/$SLURM_JOB_ID
mkdir -p "$LOCAL"
cp /shared/datasets/imagenet.tar "$LOCAL/" && tar -xf "$LOCAL/imagenet.tar" -C "$LOCAL"
python train.py --data "$LOCAL/imagenet"
# SLURM tự dọn $TMPDIR khi job kết thúc (tùy cấu hình cụm — kiểm tra với admin)
```
