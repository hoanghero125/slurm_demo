# Kịch bản demo SLURM — biến thể tổng quát (35 phút)

> **Đây KHÔNG phải kịch bản chính.** Kịch bản chính cho khán giả ML/AI là
> [`../KICH-BAN.md`](../KICH-BAN.md).
>
> Dùng file này khi khán giả là nhóm HPC tổng quát (không tập trung GPU): kỹ sư
> mô phỏng, sinh học tính toán, tài chính định lượng... Nó bỏ toàn bộ phần GPU,
> checkpoint/requeue và DDP, đổi lại có màn pipeline phụ thuộc đầy đủ hơn.
> Các script trong `scripts/` dùng chung cho cả hai bản.

---

**Mạch chuyện xuyên suốt:** một nghiên cứu sinh cần thử 8 cấu hình siêu tham số.
Cô ấy bắt đầu bằng cách chạy tay trên máy trạm, rồi từng bước chuyển sang SLURM.
Mỗi màn giải quyết đúng một nỗi đau mà màn trước để lộ ra.

> **Nguyên tắc dẫn dắt:** đừng liệt kê lệnh. Mỗi lệnh mới phải xuất hiện như
> câu trả lời cho một vấn đề khán giả vừa nhìn thấy.

---

## Màn 0 — Câu hỏi mở đầu (2 phút, không gõ lệnh)

Chiếu một vòng lặp bash lên màn hình:

```bash
for lr in 0.0005 0.001 0.005 0.01; do
  for bs in 32 64; do
    python train.py --lr $lr --bs $bs      # mỗi lần ~15 giây
  done
done
```

Hỏi khán giả 3 câu:
1. Chạy tuần tự hết bao lâu? *(8 × 15s = 2 phút — nhưng nếu mỗi job là 6 tiếng?)*
2. Máy có 64 core. Vòng lặp này dùng bao nhiêu? *(1)*
3. Nếu đồng nghiệp cũng chạy cùng lúc thì sao? *(tranh nhau RAM, cả hai cùng chậm)*

**Chốt:** SLURM không làm code bạn chạy nhanh hơn. Nó trả lời câu hỏi
*"ai được dùng cái gì, khi nào"* — và nhờ đó bạn dùng hết được cụm.

---

## Màn 1 — Cụm có gì? (4 phút)

```bash
sinfo                        # tổng quan partition
sinfo -N -l                  # chi tiết từng node: CPU, RAM, state
scontrol show node localhost # tất tần tật về 1 node
squeue                       # ai đang chạy gì
```

**Điểm nhấn khi nói:**
- Cột `STATE`: `idle` = rảnh, `mix` = dùng một phần, `alloc` = đầy, `drain` = admin đang bảo trì.
- `PARTITION` là *hàng đợi*, không phải phần cứng. Cùng một node có thể thuộc nhiều partition với giới hạn thời gian khác nhau — chỉ vào `debug` (30 phút) và `long` (1 ngày) trong config.
- Dấu `*` cạnh tên partition = mặc định.

Chạy job đầu tiên, ngay lập tức:

```bash
srun hostname                # SLURM cấp tài nguyên, chạy, trả kết quả
srun -n4 hostname            # 4 task
srun -n4 --cpus-per-task=2 bash -c 'echo "task $SLURM_PROCID trên $(hostname)"'
```

**Nói:** `srun` chạy đồng bộ — terminal của bạn bị khóa. Ổn cho việc thử nghiệm,
vô dụng cho job 6 tiếng. Đó là lý do có `sbatch`.

---

## Màn 2 — Job batch đầu tiên (5 phút)

Mở `scripts/01-hello.sh`, đọc phần header cho khán giả:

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
scontrol show job <JOBID>     # xem toàn bộ hợp đồng đã được ghi nhận
cat logs/hello-<JOBID>.out
```

Trong lúc chờ, chỉ vào các biến môi trường trong output. Nhấn mạnh
`$SLURM_CPUS_PER_TASK` — **đây là cách bạn nói cho code biết nó được cấp bao
nhiêu core** (`torch.set_num_threads`, `OMP_NUM_THREADS`, `n_jobs=`...).
Rất nhiều người xin 16 core rồi để thư viện tự dò ra 64 core của cả node.

Nộp thêm một job rồi hủy, để cho thấy vòng đời đầy đủ:

```bash
sbatch --wrap="sleep 300"
scancel <JOBID>
scancel -u $USER --name=hello    # hủy theo tên
```

---

## Màn 3 — Hai thất bại cố ý (6 phút) ⭐ *phần đáng nhớ nhất*

Đây là phần khán giả sẽ nhớ sau 1 tuần. Đừng bỏ.

### 3a. Hết giờ

```bash
sbatch scripts/02-fail-timeout.sh    # xin 20s, cần 120s
squeue -u $USER                      # xem đồng hồ chạy
# ...chờ ~20 giây...
cat logs/timeout-<JOBID>.out
```

Job bị giết giữa chừng. State = `TIMEOUT`.

**Nói:** SLURM không quan tâm bạn đã chạy được 99%. Hết giờ là giết. Đây là
tính năng, không phải lỗi — nếu không thì một job treo sẽ chiếm node vĩnh viễn.
Bài học: luôn checkpoint, và xin dư thời gian một chút.

### 3b. Hết RAM

```bash
sbatch scripts/03-fail-oom.sh        # xin 100MB, cấp phát 600MB
cat logs/oom-<JOBID>.out
sacct -j <JOBID> --format=JobID,State,MaxRSS,ReqMem
```

State = `OUT_OF_MEMORY`. **Nói:** Trên máy trạm, chương trình ngốn RAM sẽ làm
chậm cả máy và ảnh hưởng mọi người. Trong cgroup của SLURM, nó chỉ tự giết
chính nó. Hàng xóm của bạn không hề hay biết. Đó là *isolation*.

> ⚠️ Test trước! Xem `../setup/SETUP-RUNBOOK.md` — demo này cần cgroup cấu hình đúng.

### 3c. Vì sao job của tôi cứ PENDING?

```bash
sbatch --exclusive --time=20:00 --wrap="sleep 1200"   # chiếm trọn node
sbatch scripts/01-hello.sh                            # job này sẽ phải chờ
squeue -o "%.8i %.10j %.8T %.10M %.6D %20R"
squeue --start                                        # SLURM dự đoán giờ khởi chạy
```

Đọc cột `NODELIST(REASON)` cho khán giả: `Resources` = không đủ tài nguyên;
`Priority` = có job khác được ưu tiên hơn; `Dependency` = đang chờ job khác.

**Nói:** 90% câu hỏi gửi cho admin HPC là "sao job tôi chưa chạy". Cột này trả
lời hầu hết chúng. Nhớ `scancel` job chiếm chỗ trước khi sang màn sau!

---

## Màn 4 — Job array (7 phút) ⭐ *phần có giá trị thực tế cao nhất*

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
tham số — đây là mẫu thiết kế bạn sẽ dùng đi dùng lại suốt đời. Còn `%4` giới
hạn 4 job chạy đồng thời, để bạn không chiếm sạch cụm khi array có 10.000 task.

```bash
sbatch scripts/04-sweep.sh
squeue -u $USER               # xem 8 dòng cùng một JobID gốc: 1234_1, 1234_2...
watch -n 2 squeue -u $USER    # để chạy nền trong lúc nói tiếp
```

Trong lúc chờ, nói về những gì array cho bạn *miễn phí*:
- Chỉ chạy lại task hỏng: `scontrol requeue 1234_5` hoặc `sbatch --array=5,7`
- Hủy 1 task: `scancel 1234_5`. Hủy cả array: `scancel 1234`
- Chỉ tốn **một** lần lập lịch, thay vì 8 lần `sbatch` trong vòng lặp bash

```bash
ls logs/sweep-*                # %A = id gốc, %a = số thứ tự task
ls results/
```

---

## Màn 5 — Pipeline có phụ thuộc (5 phút)

```bash
cat scripts/run-pipeline.sh
bash scripts/run-pipeline.sh
squeue -u $USER -o "%.10i %.14j %.8T %.24E"
```

Cột `E` (DEPENDENCY) hiện rõ job nào đang chờ job nào.

**Nói:** `afterok` = chỉ chạy nếu job trước THÀNH CÔNG. Còn có `afterany`
(chạy dù thành hay bại), `afternotok` (chỉ khi thất bại — hữu ích cho job dọn
dẹp/báo lỗi), và `singleton` (không chạy trùng job cùng tên).

Điểm mấu chốt: bạn nộp cả pipeline lúc 5 giờ chiều rồi về nhà. SLURM lo phần
điều phối. Không cần một máy nào ngồi canh và `ssh` vòng quanh.

Chờ pipeline xong rồi mở kết quả:

```bash
cat logs/collect-*.out         # bảng xếp hạng 8 cấu hình
```

---

## Màn 6 — Bạn đã dùng hết những gì đã xin chưa? (4 phút)

```bash
sacct -j <SWEEP_JOBID> --format=JobID,JobName%12,State,Elapsed,MaxRSS,ReqMem,AllocCPUS
seff <JOBID>
```

`seff` in ra `Memory Efficiency: 3.2% of 8.00 GB` — chiếu con số này lên và
để nó tự nói.

**Chốt bài:** Xin dư tài nguyên không "an toàn hơn" — nó khiến job của bạn chờ
lâu hơn (khó lấp chỗ trống hơn), và làm cụm rỗng đi trong khi hàng đợi vẫn dài.
Chạy `seff` sau job đầu tiên, rồi chỉnh `--mem` và `--time` cho lần sau.
Đó là thói quen tạo khác biệt lớn nhất giữa người mới và người dùng thạo.

> Cần slurmdbd mới có `sacct`/`seff`. Nếu môi trường demo không có, thay bằng
> `/usr/bin/time -v` bên trong job script để đo `Maximum resident set size`.

---

## Màn 7 — Kết (2 phút)

Quay lại 3 câu hỏi ở Màn 0 và trả lời từng câu bằng thứ vừa demo:

| Câu hỏi ban đầu | Câu trả lời của SLURM |
|---|---|
| Chạy tuần tự quá lâu | Job array — song song hóa bằng một dòng |
| Chỉ dùng 1/64 core | `--cpus-per-task` + biến môi trường |
| Tranh chấp với đồng nghiệp | Hàng đợi + cgroup cô lập tài nguyên |

Phát `CHEATSHEET.md` cho khán giả.

---

## Phòng khi có sự cố

| Sự cố | Xử lý |
|---|---|
| Node ở trạng thái `drain` | `sudo scontrol update nodename=<node> state=resume` |
| Job kẹt `PENDING` không rõ lý do | `scontrol show job <id>` — đọc trường `Reason` |
| Demo OOM không giết job | Bỏ qua, chuyển thẳng sang 3c. Đừng debug cgroup trước khán giả |
| `sacct` báo lỗi | slurmdbd chưa bật — bỏ Màn 6, hoặc chỉ dùng `scontrol show job` |
| Chạy quá giờ | Cắt Màn 5 (pipeline). Màn 3 và 4 là phần không thể bỏ |

## Nếu chỉ có 15 phút

Giữ: Màn 0 → Màn 1 (rút gọn) → Màn 2 → Màn 3a → Màn 4 → Màn 7.
Bỏ: OOM, pending, pipeline, accounting.
