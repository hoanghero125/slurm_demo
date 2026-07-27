# Kịch bản demo SLURM cho nhóm ML/AI — 45 phút

**Đây là tài liệu duy nhất bạn cần mang theo khi demo.** Mọi lời dẫn đều nằm ở đây.

**Mạch chuyện:** một nghiên cứu sinh cần thử 8 cấu hình siêu tham số, mỗi cấu hình
6 tiếng trên GPU. Cô ấy bắt đầu bằng vòng lặp bash trên máy trạm, rồi từng bước
chuyển sang SLURM. Mỗi màn giải quyết đúng một nỗi đau mà màn trước để lộ ra.

> **Nguyên tắc dẫn dắt:** đừng liệt kê lệnh. Mỗi lệnh mới phải xuất hiện như câu
> trả lời cho một vấn đề khán giả vừa nhìn thấy.

## Thứ tự chạy

| Màn | Nội dung | Phút |
|---|---|---|
| 0 | Đặt vấn đề: 8 cấu hình × 6 tiếng GPU | 2 |
| 1 | Cụm có bao nhiêu GPU, loại gì | 4 |
| 2 | Job batch đầu tiên — bản hợp đồng `#SBATCH` | 4 |
| 3 | **GPU job + `CUDA_VISIBLE_DEVICES`** ⭐ | 6 |
| 4 | Ba thất bại cố ý | 5 |
| 5 | **Job array — quét siêu tham số** ⭐ | 6 |
| 6 | **Checkpoint + requeue** ⭐⭐ | 8 |
| 7 | Đa GPU với `torchrun` | 6 |
| 8 | Giám sát & hiệu suất | 5 |
| 9 | Kết | 2 |
| — | *(tùy chọn)* Pipeline có phụ thuộc | +5 |

Chuẩn bị môi trường: đưa `setup/SETUP-RUNBOOK.md` cho Claude Code thực thi, rồi đọc `READINESS.md` nó sinh ra. **Không có GPU?** Xem mục cuối tài liệu —
Màn 6 vẫn chạy nguyên vẹn, các màn khác đều có phương án thay thế.

---

## Màn 0 — Đặt vấn đề (2 phút, không gõ lệnh)

Chiếu lên màn hình:

```bash
for lr in 0.0005 0.001 0.005 0.01; do
  for bs in 32 64; do
    python train.py --lr $lr --bs $bs      # mỗi lần ~6 TIẾNG trên 1 GPU
  done
done
```

Hỏi khán giả 3 câu, chờ họ trả lời:

1. Chạy tuần tự hết bao lâu? → *48 tiếng, hai ngày*
2. Cụm có 8 GPU rảnh. Vòng lặp này dùng mấy? → *1*
3. Nếu SSH rớt ở giờ thứ 5 của lần chạy thứ 6 thì sao? → *mất trắng*

**Chốt:** câu 3 mới là câu đau nhất. Màn 6 sẽ trả lời nó.

Và nói trước một câu để định kỳ vọng: SLURM không làm code bạn chạy nhanh hơn.
Nó trả lời câu hỏi *"ai được dùng cái gì, khi nào"* — và nhờ đó bạn dùng hết
được cụm.

---

## Màn 1 — Cụm có bao nhiêu GPU (4 phút)

```bash
sinfo                                    # tổng quan partition
sinfo -o "%20N %10c %10m %30G %10T"      # cột G = GRES, tức GPU
scontrol show node <node> | grep -i gres
squeue -o "%.8i %.10u %.8T %.20b %R"     # cột b = GRES đã cấp
```

**Điểm nhấn khi nói:**

- Cột `STATE`: `idle` = rảnh, `mix` = dùng một phần, `alloc` = đầy, `drain` = admin đang bảo trì.
- `PARTITION` là *hàng đợi*, không phải phần cứng. Cùng một node có thể thuộc
  nhiều partition với giới hạn thời gian khác nhau. Dấu `*` = partition mặc định.
- GPU trong SLURM là *generic resource* (GRES). Nhiều cụm khai báo cả loại máy:
  `gpu:a100:4` nghĩa là 4 con A100.

```bash
--gres=gpu:1            # một GPU bất kỳ
--gres=gpu:a100:2       # hai con A100
--constraint=a100       # hoặc lọc qua feature của node
```

**Nói:** GPU là tài nguyên đắt và luôn thiếu. Cột `%b` cho bạn thấy ngay ai đang
giữ GPU nào — và vì sao job của bạn phải chờ.

Chạy job đầu tiên ngay lập tức, để khán giả thấy nó không đáng sợ:

```bash
srun hostname
srun -n4 bash -c 'echo "task $SLURM_PROCID trên $(hostname)"'
```

**Nói:** `srun` chạy đồng bộ — terminal của bạn bị khóa. Ổn cho việc thử nghiệm,
vô dụng cho job 6 tiếng. Đó là lý do có `sbatch`.

---

## Màn 2 — Job batch đầu tiên (4 phút)

Mở `scripts/01-hello.sh`, đọc phần header:

```bash
#SBATCH --job-name=hello
#SBATCH --cpus-per-task=2
#SBATCH --mem=512M
#SBATCH --time=00:02:00
```

**Nói:** Đây chỉ là comment với bash. SLURM đọc chúng trước khi chạy. Bốn dòng
này chính là *bản hợp đồng*: bạn xin gì, và bạn cam kết không vượt quá.

```bash
sbatch scripts/01-hello.sh
squeue -u $USER
scontrol show job <JOBID>        # xem toàn bộ hợp đồng đã được ghi nhận
cat logs/hello-<JOBID>.out
```

Trong lúc chờ, dừng lại ở `$SLURM_CPUS_PER_TASK` trong output. **Đây là điểm
đáng giá nhất của màn này với nhóm ML:**

> `$SLURM_CPUS_PER_TASK` chính là số bạn truyền vào `DataLoader(num_workers=...)`.
> Rất nhiều người để `num_workers=os.cpu_count()` — hàm đó trả về **toàn bộ core
> của node**, không phải phần được cấp cho bạn. Kết quả: 64 worker chen nhau
> trong 8 core, job chậm hơn cả khi để `num_workers=0`.

```python
import os
n = int(os.environ.get("SLURM_CPUS_PER_TASK", 1))
DataLoader(ds, num_workers=n, pin_memory=True)
```

Nộp thêm một job rồi hủy, cho thấy vòng đời đầy đủ:

```bash
sbatch --wrap="sleep 300"
scancel <JOBID>
scancel -u $USER --name=hello    # hủy theo tên
```

---

## Màn 3 — GPU job đầu tiên ⭐ (6 phút)

```bash
cat scripts/07-gpu-hello.sh
sbatch scripts/07-gpu-hello.sh
cat logs/gpu-hello-<JOBID>.out
```

Output sẽ cho thấy `CUDA_VISIBLE_DEVICES=2` (hoặc số bất kỳ), nhưng
`torch.cuda.device_count()` trả về `1`, và GPU đó là `cuda:0`.

**Đây là khoảnh khắc quan trọng nhất của màn này.** Nói chậm:

> SLURM đặt `CUDA_VISIBLE_DEVICES` cho bạn. Nó *ánh xạ lại* chỉ số GPU. Bạn được
> cấp GPU vật lý số 2, nhưng trong job của bạn nó là `cuda:0`. Luôn luôn.

Ba hệ quả, nên viết lên slide:

1. **Không bao giờ hardcode `cuda:3`.** Dùng `cuda:0`, hoặc tốt hơn: `LOCAL_RANK`.
2. **Không bao giờ tự `export CUDA_VISIBLE_DEVICES`** trong job script — bạn sẽ
   ghi đè ánh xạ của SLURM, và có thể chiếm GPU của người khác hoặc trỏ vào GPU
   không tồn tại rồi nhận lỗi rất khó hiểu.
3. **`nvidia-smi` trong job chỉ thấy GPU của bạn.** Đừng hoảng khi nó không liệt
   kê đủ 8 con.

Nếu cụm có ≥2 GPU, minh họa cực mạnh: nộp hai job cùng lúc, chiếu output cạnh
nhau — cả hai đều báo `cuda:0`, nhưng `CUDA_VISIBLE_DEVICES` khác nhau.

---

## Màn 4 — Ba thất bại cố ý (5 phút)

Đây là phần khán giả sẽ nhớ sau một tuần. Đừng bỏ.

### 4a. Hết giờ

```bash
sbatch scripts/02-fail-timeout.sh    # xin 20s, cần 120s
squeue -u $USER                      # xem đồng hồ chạy
# ...chờ ~20 giây...
cat logs/timeout-<JOBID>.out
```

State = `TIMEOUT`. **Nói:** SLURM không quan tâm bạn đã chạy được 99%. Hết giờ
là giết. Đây là tính năng, không phải lỗi — nếu không thì một job treo sẽ chiếm
GPU vĩnh viễn. Bài học: luôn checkpoint (Màn 6), và xin dư thời gian một chút.

### 4b. Hết RAM — và phân biệt với CUDA OOM

```bash
sbatch scripts/03-fail-oom.sh        # xin 100MB, cấp phát 600MB
cat logs/oom-<JOBID>.out
sacct -j <JOBID> --format=JobID,State,MaxRSS,ReqMem
```

State = `OUT_OF_MEMORY`. Rồi chiếu bảng này lên — đây là hiểu lầm phổ biến nhất
ở người mới dùng cụm GPU:

| Loại lỗi | Ai giới hạn | Xin thêm bằng cách nào |
|---|---|---|
| `OUT_OF_MEMORY` (state của job) | SLURM, qua cgroup | `--mem` — **RAM của máy** |
| `torch.OutOfMemoryError: CUDA out of memory` | Không ai. Là VRAM của GPU | Giảm batch size, hoặc xin GPU to hơn |

**Nói rõ:** `--mem=64G` **không** cho bạn thêm một byte VRAM nào. SLURM cấp cả
GPU cho bạn — nó không chia nhỏ VRAM được (trừ khi cụm bật MIG/MPS). CUDA OOM là
bài toán của code bạn, không phải của scheduler.

> ⚠️ Demo 4b cần cgroup cấu hình đúng. `setup/verify.sh` đã kiểm tra sẵn — xem dòng "Màn 4b" trong `READINESS.md`.
> Nếu không chặn được, bỏ phần chạy lệnh và chỉ chiếu bảng đối chiếu.

### 4c. Vì sao job của tôi cứ PENDING?

```bash
sbatch --exclusive --time=20:00 --wrap="sleep 1200"   # chiếm trọn node
sbatch scripts/01-hello.sh                            # job này sẽ phải chờ
squeue -o "%.8i %.10j %.8T %.10M %.6D %20R"
squeue --start                                        # SLURM dự đoán giờ khởi chạy
```

Đọc cột `NODELIST(REASON)`: `Resources` = không đủ tài nguyên; `Priority` = có
job khác được ưu tiên hơn; `Dependency` = đang chờ job khác.

**Nói:** 90% câu hỏi gửi cho admin HPC là "sao job tôi chưa chạy". Cột này trả
lời hầu hết chúng. **Nhớ `scancel` job chiếm chỗ trước khi sang màn sau!**

---

## Màn 5 — Job array quét siêu tham số ⭐ (6 phút)

Quay lại vòng lặp ở Màn 0. Giờ giải quyết nó bằng một dòng.

```bash
cat scripts/params.txt        # 8 dòng, mỗi dòng 1 cấu hình
cat scripts/04-sweep.sh
```

Chỉ vào 3 dòng cốt lõi:

```bash
#SBATCH --array=1-8%4
PARAM=$(sed -n "${SLURM_ARRAY_TASK_ID}p" scripts/params.txt)
read -r LR BS <<< "$PARAM"
```

**Nói:** `SLURM_ARRAY_TASK_ID` chạy từ 1 đến 8. Dùng nó làm *số dòng* trong file
tham số — đây là mẫu thiết kế bạn sẽ dùng đi dùng lại suốt đời. Nó chính là cách
thay thế `wandb sweep` hay `optuna` khi bạn chỉ cần grid search đơn giản.

Còn `%4`:

> Với CPU thì `%4` là phép lịch sự. Với GPU thì nó là **bắt buộc về mặt xã hội**.
> Một array 100 task không giới hạn sẽ nuốt sạch GPU của cả lab trong nhiều giờ,
> và bạn sẽ nhận email không vui từ admin.

```bash
sbatch scripts/04-sweep.sh
squeue -u $USER               # 8 dòng cùng JobID gốc: 1234_1, 1234_2...
watch -n 2 squeue -u $USER    # để chạy nền trong lúc nói tiếp
```

Trong lúc chờ, nói về những gì array cho bạn *miễn phí*:

- Chỉ chạy lại task hỏng: `scontrol requeue 1234_5` hoặc `sbatch --array=5,7`
- Hủy 1 task: `scancel 1234_5`. Hủy cả array: `scancel 1234`
- Chỉ tốn **một** lần lập lịch, thay vì 8 lần `sbatch` trong vòng lặp bash

```bash
ls logs/sweep-*        # %A = id gốc, %a = số thứ tự task
ls results/
```

> Nếu cụm có GPU, thêm `#SBATCH --gres=gpu:1` vào `04-sweep.sh` trước buổi demo.

---

## Màn 6 — Checkpoint + requeue ⭐⭐ (8 phút) — *phần giá trị nhất*

Mở đầu bằng câu hỏi: **"Cụm giới hạn job tối đa 24 tiếng. Việc huấn luyện của
bạn cần 60 tiếng. Làm sao?"**

Để khán giả đoán vài giây, rồi mở script:

```bash
cat scripts/08-train-ckpt.sh
```

Chỉ vào ba dòng làm nên tất cả:

```bash
#SBATCH --signal=B:USR1@30    # báo trước 30 giây trước khi hết giờ
#SBATCH --requeue             # cho phép job quay lại hàng đợi
#SBATCH --open-mode=append    # không ghi đè log của lần chạy trước
```

Và cái bẫy kỹ thuật — dừng lại 30 giây ở đây:

```bash
python3 scripts/train_ckpt.py &     # chạy NỀN
PY_PID=$!
wait "$PY_PID"                      # rồi wait
```

> Nếu bạn gọi `python train.py` trực tiếp, bash sẽ không xử lý `trap` cho đến khi
> python kết thúc — tức là quá muộn, job đã bị giết. Phải `&` rồi `wait`. Đây là
> lỗi mà gần như ai cũng mắc lần đầu.

Phía Python chỉ cần 5 dòng (`scripts/train_ckpt.py`):

```python
_stop = False
def _h(sig, frm):
    global _stop; _stop = True
signal.signal(signal.SIGUSR1, _h)

for epoch in range(start_epoch, EPOCHS):
    train_one_epoch()
    if _stop:
        save_checkpoint(epoch); sys.exit(0)
```

Chạy demo:

```bash
sbatch scripts/08-train-ckpt.sh
tail -f logs/ckpt-<JOBID>.out      # đợi ~60 giây, để log cuộn trên màn hình
```

Khán giả sẽ thấy trong **cùng một file log**:

```
===== Lần chạy #0 | job 1234 | 14:20:05 =====
[start]  Không có checkpoint -> huấn luyện từ đầu
  epoch  1/30  acc=0.5133
  ...
[signal] Nhận SIGUSR1, sẽ lưu sau khi xong epoch hiện tại
[ckpt]   Đã lưu tại epoch 20
===== Lần chạy #1 | job 1234 | 14:21:40 =====
[resume] Tìm thấy checkpoint -> tiếp tục từ epoch 20
  epoch 21/30  acc=...
```

**Chốt:** Job tự lưu, tự xếp lại hàng, tự chạy tiếp — cùng một `JOBID`, và
`SLURM_RESTART_COUNT` đếm số lần. Bạn nộp một lần rồi về nhà; việc huấn luyện 60
tiếng tự chia thành ba lượt 24 tiếng.

Thêm 30 giây về **preemption**: nhiều cụm có partition rẻ/ưu tiên thấp, job ở đó
có thể bị giết bất cứ lúc nào để nhường GPU. Với cơ chế trên, bạn dùng được
những partition đó một cách an toàn — và đó thường là cách nhanh nhất để có GPU.

---

## Màn 7 — Đa GPU với `torchrun` (6 phút)

```bash
cat scripts/09-ddp.sh
sbatch scripts/09-ddp.sh
cat logs/ddp-<JOBID>.out
```

Mỗi rank in ra một dòng, `all_reduce` cho kết quả đúng ⇒ các GPU đã nói chuyện
được với nhau.

Ba dòng đáng giải thích:

```bash
export MASTER_ADDR=$(scontrol show hostnames "$SLURM_JOB_NODELIST" | head -n1)
export MASTER_PORT=$((20000 + SLURM_JOB_ID % 20000))
srun torchrun --nnodes=$SLURM_NNODES --nproc_per_node=2 ...
```

- `scontrol show hostnames` giãn chuỗi nén `node[01-04]` thành từng dòng — rank 0
  nằm ở node đầu tiên.
- Cổng phải **dẫn xuất từ JOBID**. Hardcode `29500` thì hai job của bạn trên cùng
  một node sẽ đụng cổng và treo ở bước rendezvous, không báo lỗi rõ ràng.
- Sơ đồ tiến trình — có hai trường phái, **đừng trộn**:
  - **A:** `--ntasks-per-node=1` + `torchrun --nproc_per_node=N` *(script này dùng A)*
  - **B:** `--ntasks-per-node=N` + `srun python train.py`, đọc rank từ `SLURM_PROCID`

  Trộn A và B là nguyên nhân phổ biến nhất của DDP treo im lặng.

> Chỉ có 1 GPU? Đổi `--gres=gpu:2` → `gpu:1` và `GPUS_PER_NODE=1`. Vẫn chạy được
> và vẫn minh họa đúng cấu trúc.

---

## Màn 8 — Giám sát & hiệu suất (5 phút)

### Gắn vào job đang chạy

```bash
sbatch scripts/07-gpu-hello.sh
srun --jobid=<ID> --overlap --pty nvidia-smi        # xem GPU đang làm gì
srun --jobid=<ID> --overlap --pty bash              # mở shell trên node đó
```

**Nói:** Đây là cách debug đúng. Đừng `ssh` thẳng vào node — bạn sẽ ở ngoài
cgroup của job và thấy thông tin sai. Cờ `--overlap` là bắt buộc trên SLURM mới.

### Sau khi job xong

```bash
sacct -j <ID> --format=JobID,State,Elapsed,MaxRSS,ReqMem,AllocCPUS,AllocTRES%40
seff <ID>
```

`seff` in ra `Memory Efficiency: 3.2% of 8.00 GB` — chiếu con số này lên và để
nó tự nói. Xin dư tài nguyên không "an toàn hơn": job khó lấp chỗ trống hơn nên
chờ lâu hơn, và cụm rỗng đi trong khi hàng đợi vẫn dài.

Rồi nói câu quan trọng nhất của màn này:

> **`seff` không cho bạn biết gì về hiệu suất GPU.** Nó chỉ đo CPU và RAM.

Một job giữ A100 suốt 12 tiếng ở mức sử dụng 4% vẫn được `seff` chấm điểm tốt.
Muốn biết sự thật, phải tự ghi lại trong job script:

```bash
nvidia-smi --query-gpu=timestamp,utilization.gpu,memory.used \
           --format=csv -l 30 > logs/gpu-$SLURM_JOB_ID.csv &
NVPID=$!
python train.py
kill $NVPID
```

**Chốt bài:** GPU rảnh trong khi job đang chạy gần như luôn là do *nghẽn dữ liệu*,
không phải do model. Thủ phạm thường gặp: `num_workers=0`, hoặc đọc dataset trực
tiếp từ NFS/Lustre. Cách sửa nhanh nhất là chép dữ liệu vào ổ cục bộ của node ở
đầu job script:

```bash
LOCAL=${TMPDIR:-/tmp}/$SLURM_JOB_ID
mkdir -p "$LOCAL"
cp /shared/datasets/data.tar "$LOCAL/" && tar -xf "$LOCAL/data.tar" -C "$LOCAL"
python train.py --data "$LOCAL"
```

> Cần slurmdbd mới có `sacct`/`seff`. Nếu môi trường demo không có, thay bằng
> `/usr/bin/time -v` trong job script để đo `Maximum resident set size`.

---

## Màn 9 — Kết (2 phút)

Quay lại 3 câu hỏi ở Màn 0 và trả lời từng câu bằng thứ vừa demo:

| Câu hỏi ban đầu | Câu trả lời của SLURM |
|---|---|
| 48 tiếng chạy tuần tự | Job array — 8 GPU song song, còn 6 tiếng |
| Chỉ dùng 1/8 GPU | `--gres` + throttle `%N` |
| SSH rớt là mất trắng | `--signal` + `--requeue` + checkpoint |

Phát `CHEATSHEET.md` cho khán giả.

---

## Màn tùy chọn — Pipeline có phụ thuộc (+5 phút)

Chèn sau Màn 5 nếu bạn dư thời gian. Mẫu preprocess → train → eval rất hay gặp
trong ML.

```bash
cat scripts/run-pipeline.sh
bash scripts/run-pipeline.sh
squeue -u $USER -o "%.10i %.14j %.8T %.24E"     # cột E = DEPENDENCY
```

**Nói:** `afterok` = chỉ chạy nếu job trước THÀNH CÔNG. Còn có `afterany` (chạy
dù thành hay bại), `afternotok` (chỉ khi thất bại — hữu ích cho job báo lỗi), và
`singleton` (không chạy trùng job cùng tên).

Điểm mấu chốt: bạn nộp cả pipeline lúc 5 giờ chiều rồi về nhà. Không cần máy nào
ngồi canh và `ssh` vòng quanh.

```bash
cat logs/collect-*.out         # bảng xếp hạng 8 cấu hình
```

---

## Phương án không có GPU

Nếu môi trường demo (Docker, VM) không có GPU thật:

| Màn | Cách xử lý |
|---|---|
| 1 | GPU giả đã được dựng sẵn nếu bạn theo `setup/SETUP-RUNBOOK.md` (`/dev/fakegpu[0-1]`, major 195). `sinfo`/`squeue`/`--gres` hiển thị đúng, chỉ không chạy được CUDA. |
| 3 | Thay `nvidia-smi` bằng `echo $CUDA_VISIBLE_DEVICES` — SLURM **vẫn set biến này** dù GPU là giả. Vẫn dạy được bài học ánh xạ chỉ số. |
| 4 | Chạy bình thường, chỉ mất phần `nvidia-smi`. Bảng CUDA-OOM vẫn chiếu được. |
| 5 | Bỏ dòng `--gres`, chạy nguyên vẹn. |
| 6 | **Chạy nguyên vẹn.** Bỏ dòng `--gres` là xong — màn này không cần GPU. |
| 7 | Bỏ, hoặc đổi backend `nccl` → `gloo` và chạy trên CPU với `--ntasks=2`. |
| 8 | Bỏ phần `nvidia-smi`, giữ `seff` và `srun --overlap --pty bash`. |

Thành thật với khán giả rằng đây là GPU giả — hiệu quả hơn là để ai đó phát hiện
ra giữa chừng.

---

## Phòng khi có sự cố

| Sự cố | Xử lý |
|---|---|
| Node ở trạng thái `drain` | `sudo scontrol update nodename=<node> state=resume` |
| Job kẹt `PENDING` không rõ lý do | `scontrol show job <id>` — đọc trường `Reason` |
| Demo OOM không giết job | Bỏ qua, chuyển thẳng sang 4c. Đừng debug cgroup trước khán giả |
| `sacct` báo lỗi | slurmdbd chưa bật — cắt phần cuối Màn 8 |
| DDP treo không báo lỗi | Gần như luôn là đụng `MASTER_PORT` hoặc trộn trường phái A/B |
| Chạy quá giờ | Cắt Màn 7 trước, rồi Màn 8. **Màn 6 không được cắt.** |

## Nếu chỉ có 25 phút

Giữ: Màn 0 → 1 → 3 → 5 → 6 → 9.
Bỏ: Màn 2 (gộp lời dẫn `SLURM_CPUS_PER_TASK` vào Màn 3), Màn 4, Màn 7, Màn 8.
