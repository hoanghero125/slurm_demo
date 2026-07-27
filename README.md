# slurm-demo — bộ demo SLURM cho seminar ML/AI

---

## Bắt đầu nhanh

**Nếu bạn đã có tài khoản trên một cụm SLURM thật:**

```bash
git clone <repo-url> && cd slurm-demo
bash setup/verify.sh          # kiểm tra cụm, sinh READINESS.md
```

**Nếu bạn cần tự dựng cụm (chỉ cần Docker):**

```bash
git clone <repo-url> && cd slurm-demo
make build && make up         # dựng cụm 2 node + accounting
make verify                   # kiểm tra sẵn sàng (8-12 phút)
make shell                    # vào cụm để trình bày
```

**Hoặc để agent làm hết:** đưa Claude Code câu này —

> Đọc `setup/SETUP-RUNBOOK.md` và thực thi.

Runbook tự nhận dạng môi trường, chọn nhánh phù hợp, và có cổng kiểm tra sau mỗi
bước để không báo "xong" khi thực ra hỏng.

---

## Buổi demo gồm những gì

Mạch chuyện xuyên suốt: một nghiên cứu sinh cần thử 8 cấu hình siêu tham số, mỗi
cấu hình 6 tiếng GPU. Cô ấy bắt đầu bằng vòng lặp bash trên máy trạm rồi từng
bước chuyển sang SLURM. Mỗi màn giải quyết đúng một nỗi đau mà màn trước để lộ ra.

| Màn | Nội dung | Phút |
|---|---|---|
| 0 | Đặt vấn đề — không gõ lệnh | 2 |
| 1 | `sinfo`, `squeue`, khảo sát GPU của cụm | 4 |
| 2 | `sbatch` và bản hợp đồng `#SBATCH` | 4 |
| 3 | **GPU job + `CUDA_VISIBLE_DEVICES`** ⭐ | 6 |
| 4 | Ba thất bại cố ý: TIMEOUT, OOM, PENDING | 5 |
| 5 | **Job array — quét siêu tham số** ⭐ | 6 |
| 6 | **Checkpoint + requeue** ⭐⭐ | 8 |
| 7 | Đa GPU với `torchrun` | 6 |
| 8 | Giám sát và hiệu suất | 5 |
| 9 | Kết | 2 |

Ba màn đánh dấu ⭐ là phần khán giả nhớ lâu nhất. **Màn 6 là màn duy nhất không
nên cắt** — nó trả lời câu hỏi "cụm giới hạn 24 tiếng nhưng tôi cần 60 tiếng".

Kịch bản còn cài sẵn những hiểu lầm phổ biến của người mới dùng cụm GPU:
`--mem` không phải VRAM, `os.cpu_count()` đếm nhầm số core được cấp, `seff` mù
với hiệu suất GPU, và `MASTER_PORT` hardcode làm DDP treo im lặng.

---

## Cấu trúc repo

| Đường dẫn | Nội dung |
|---|---|
| **`KICH-BAN.md`** | **Kịch bản trình bày. Đây là file bạn mở khi demo.** |
| **`CHEATSHEET.md`** | Bản tra cứu để phát cho khán giả (phần A cơ bản, phần B GPU) |
| `setup/SETUP-RUNBOOK.md` | Runbook dựng môi trường, viết cho agent thực thi |
| `setup/verify.sh` | Kiểm tra từng màn, sinh `READINESS.md` |
| `setup/jobstats` | Bản thay thế `seff` khi cụm không cài sẵn |
| `setup/docker/` | Cụm SLURM 5 container: mysql, slurmdbd, slurmctld, c1, c2 |
| `scripts/` | 9 script demo, khớp từng dòng với lời dẫn trong kịch bản |
| `docs/kich-ban-tong-quat.md` | Biến thể cho khán giả HPC tổng quát, không GPU |
| `Makefile` | `make help` để xem toàn bộ lệnh |

### Các script demo

| File | Dùng ở màn | Minh hoạ |
|---|---|---|
| `01-hello.sh` | 2 | `#SBATCH`, biến môi trường, vòng đời job |
| `02-fail-timeout.sh` | 4a | Job bị giết khi hết `--time` |
| `03-fail-oom.sh` | 4b | Job bị cgroup chặn khi vượt `--mem` |
| `04-sweep.sh` + `params.txt` | 5 | Job array, `SLURM_ARRAY_TASK_ID` làm số dòng |
| `05-prepare.sh`, `06-collect.sh`, `run-pipeline.sh` | tùy chọn | Pipeline `--dependency=afterok` |
| `07-gpu-hello.sh` | 3 | Ánh xạ `CUDA_VISIBLE_DEVICES` |
| `08-train-ckpt.sh` + `train_ckpt.py` | 6 | `--signal=B:USR1` → checkpoint → `scontrol requeue` |
| `09-ddp.sh` + `ddp_demo.py` | 7 | `torchrun` đa GPU, rendezvous qua `MASTER_ADDR` |

---

## Yêu cầu

**Nhánh cụm thật:** tài khoản trên cụm SLURM ≥ 20.11. Không cần quyền admin.

**Nhánh Docker:** Docker Engine + `docker compose` v2, tối thiểu 4 vCPU / 8 GB
RAM / 10 GB đĩa trống. Cụm dựng ra dùng SLURM 23.11 (gói Ubuntu 24.04).

---

## Giới hạn cần biết

**Cụm Docker dùng GPU giả.** `entrypoint.sh` tạo `/dev/fakegpu[0-1]` bằng `mknod`
với major 195, nên SLURM cấp phát được và **vẫn set `CUDA_VISIBLE_DEVICES`** —
đủ để Màn 3 dạy bài học ánh xạ chỉ số. Nhưng **không chạy được CUDA thật**, nên
Màn 7 (DDP) cần cụm có GPU thật, hoặc đổi backend `nccl` → `gloo` để chạy trên CPU.
Nếu demo trên GPU giả, hãy nói rõ với khán giả — tốt hơn là để ai đó phát hiện
giữa chừng.

**Demo OOM (Màn 4b) phụ thuộc cgroup.** Một số môi trường Docker không truyền
cgroup v2 vào container và job sẽ chạy bình thường thay vì bị giết. `verify.sh`
kiểm tra việc này và báo trong `READINESS.md`; nếu không chặn được thì bỏ phần
chạy lệnh, chỉ chiếu bảng đối chiếu.

**Cụm Docker này không dùng cho production.** Mật khẩu để lộ trong
`docker-compose.yml`, container chạy `privileged`, không có TLS.

---

## Chuẩn bị trước buổi seminar

1. Chạy `setup/verify.sh` và xử lý hết mục ❌ trong `READINESS.md`.
2. Chạy thử **toàn bộ** kịch bản một lượt, ít nhất một ngày trước.
   `verify.sh` chỉ kiểm tra cơ chế, không kiểm tra lời dẫn và nhịp độ.
3. Dọn `logs/` và `results/` (`make clean`) để không `cat` nhầm file cũ giữa buổi.
4. Chuẩn bị sẵn log của một lần chạy thành công ở terminal thứ hai, phòng khi cụm
   bận bất thường đúng lúc demo.
