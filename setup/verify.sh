#!/bin/bash
# =============================================================================
# verify.sh — kiểm tra cụm SLURM đã sẵn sàng cho từng MÀN của buổi demo.
#
# Chạy từ thư mục gốc của repo, bằng tài khoản sẽ dùng để demo (không phải root):
#     bash setup/verify.sh
#
# Sinh ra READINESS.md với trạng thái ✅ / ⚠️ / ❌ cho từng màn.
# Mất khoảng 8–12 phút, phần lớn là chờ chu trình requeue của Màn 6.
#
# Mã thoát: 0 = không có màn nào hỏng · 1 = có màn hỏng
# =============================================================================
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

REPORT="READINESS.md"
PASS=0; WARN=0; FAIL=0
HAVE_SACCT=0

say()  { printf '%s\n' "$*" | tee -a "$REPORT"; }
ok()   { PASS=$((PASS+1)); say "- ✅ **$1** — $2"; }
warn() { WARN=$((WARN+1)); say "- ⚠️ **$1** — $2"; }
bad()  { FAIL=$((FAIL+1)); say "- ❌ **$1** — $2"; }

# Đếm số dòng khớp, luôn trả về đúng một số.
# (grep -c in "0" nhưng thoát với mã 1, nên `|| echo 0` sẽ tạo ra "0\n0".)
count_in() {  # count_in <mẫu> <file>
    local n
    n=$(grep -c -- "$1" "$2" 2>/dev/null)
    printf '%s' "${n:-0}"
}

# Trạng thái cuối của job. Ưu tiên sacct; nếu cụm không có accounting thì
# quay về scontrol (chỉ còn dữ liệu trong MinJobAge giây, mặc định 300).
job_state() {
    local jid=$1 st=""
    if [ "$HAVE_SACCT" = 1 ]; then
        st=$(sacct -n -X -j "$jid" -o State%25 2>/dev/null | head -1 | awk '{print $1}')
    fi
    if [ -z "$st" ]; then
        st=$(scontrol show job "$jid" 2>/dev/null \
             | grep -o 'JobState=[A-Z_]*' | head -1 | cut -d= -f2)
    fi
    printf '%s' "${st:-UNKNOWN}"
}

# Chờ job rời hàng đợi, tối đa <max> giây. In trạng thái cuối.
wait_job() {
    local jid=$1 max=${2:-180} i
    for ((i = 0; i < max; i += 3)); do
        squeue -h -j "$jid" -o "%T" 2>/dev/null \
            | grep -qE 'PENDING|RUNNING|COMPLETING|CONFIGURING|SUSPENDED' || break
        sleep 3
    done
    job_state "$jid"
}

# --------------------------------------------------------------------- mở đầu
mkdir -p logs results
: > "$REPORT"

say "# Báo cáo sẵn sàng — buổi demo SLURM"
say ""
say "Chạy lúc \`$(date '+%Y-%m-%d %H:%M:%S')\` · user \`$(whoami)\` · host \`$(hostname)\`"
say ""
say "## Hạ tầng"
say ""

if ! command -v sinfo >/dev/null 2>&1; then
    bad "lệnh SLURM" "không tìm thấy \`sinfo\` — SLURM chưa cài hoặc chưa vào PATH"
    say ""
    say "**Dừng kiểm tra.** Xem \`setup/SETUP-RUNBOOK.md\`."
    exit 1
fi
ok "lệnh SLURM" "phiên bản \`$(sinfo --version 2>/dev/null | awk '{print $2}')\`"

[ "$(id -u)" -eq 0 ] && warn "tài khoản" "đang chạy bằng root; nên demo bằng user thường"

if [ "$(sinfo -h -o '%T' 2>/dev/null | grep -cE 'idle|mix')" -gt 0 ]; then
    ok "node sẵn sàng" "\`$(sinfo -h -o '%D %T' | tr '\n' ' ')\`"
else
    bad "node sẵn sàng" "không có node idle/mix — chạy \`sinfo -R\` để xem lý do drain"
fi

ok "partition" "\`$(sinfo -h -o '%P' | tr -d '*' | sort -u | tr '\n' ' ')\`"

if sacct -n -X -S now-1day >/dev/null 2>&1; then
    HAVE_SACCT=1
    ok "accounting (sacct)" "hoạt động — Màn 8 chạy đủ"
else
    warn "accounting (sacct)" "không hoạt động (thiếu slurmdbd) — cắt phần cuối Màn 8"
fi

if command -v seff >/dev/null 2>&1; then
    ok "seff" "có sẵn"
elif [ -x setup/jobstats ]; then
    warn "seff" "không có — dùng \`setup/jobstats <jobid>\` thay thế trong Màn 8"
else
    warn "seff" "không có và không tìm thấy bản thay thế"
fi

if scontrol show config 2>/dev/null | grep -q 'JobRequeue *= *1'; then
    ok "JobRequeue" "đã bật — Màn 6 dùng được \`scontrol requeue\`"
else
    warn "JobRequeue" "có vẻ đang tắt — xem §2.3 SETUP-RUNBOOK.md để đổi Màn 6 sang \`sbatch \$0\`"
fi

say ""
say "## Từng màn"
say ""

# ------------------------------------------------------------------ Màn 1 & 2
if timeout 90 srun --time=00:01:00 hostname >/dev/null 2>&1; then
    ok "Màn 1 (srun)" "job tương tác chạy được"
else
    bad "Màn 1 (srun)" "srun thất bại — kiểm tra munge và slurmd"
fi

JID=$(sbatch --parsable scripts/01-hello.sh 2>/dev/null)
if [ -n "${JID:-}" ]; then
    ST=$(wait_job "$JID" 180)
    if [ -s "logs/hello-$JID.out" ]; then
        ok "Màn 2 (sbatch)" "job \`$JID\` state=\`$ST\`, log đã sinh"
    else
        bad "Màn 2 (sbatch)" "job \`$JID\` state=\`$ST\` nhưng không thấy \`logs/hello-$JID.out\`"
    fi
else
    bad "Màn 2 (sbatch)" "không nộp được job"
fi

# --------------------------------------------------------------- Màn 3 (GPU)
if sinfo -h -o "%G" 2>/dev/null | grep -q 'gpu:'; then
    JID=$(sbatch --parsable --gres=gpu:1 --time=00:02:00 \
          --output=logs/verify-gpu-%j.out \
          --wrap='echo "CVD=[$CUDA_VISIBLE_DEVICES] JOBGPUS=[$SLURM_JOB_GPUS]"' 2>/dev/null)
    if [ -n "${JID:-}" ]; then
        wait_job "$JID" 150 >/dev/null
        LINE=$(grep -o 'CVD=\[[^]]*\]' "logs/verify-gpu-$JID.out" 2>/dev/null)
        if printf '%s' "$LINE" | grep -qE 'CVD=\[[0-9]'; then
            ok "Màn 3 (GPU)" "cấp phát được và \`CUDA_VISIBLE_DEVICES\` được set (\`$LINE\`)"
        else
            warn "Màn 3 (GPU)" "cấp phát được nhưng \`CUDA_VISIBLE_DEVICES\` rỗng — đổi lời dẫn sang \`\$SLURM_JOB_GPUS\`"
        fi
    else
        bad "Màn 3 (GPU)" "cụm khai báo có gpu nhưng không xin được \`--gres=gpu:1\`"
    fi
else
    warn "Màn 3 (GPU)" "cụm không khai báo GRES gpu — theo phương án không GPU ở cuối KICH-BAN.md"
fi

# ------------------------------------------------------------ Màn 4a timeout
JID=$(sbatch --parsable scripts/02-fail-timeout.sh 2>/dev/null)
if [ -n "${JID:-}" ]; then
    ST=$(wait_job "$JID" 180)
    case "$ST" in
        TIMEOUT*) ok   "Màn 4a (timeout)" "job \`$JID\` kết thúc đúng trạng thái \`TIMEOUT\`" ;;
        *)        warn "Màn 4a (timeout)" "state=\`$ST\`, mong đợi \`TIMEOUT\`" ;;
    esac
else
    bad "Màn 4a (timeout)" "không nộp được job"
fi

# ---------------------------------------------------------------- Màn 4b OOM
JID=$(sbatch --parsable scripts/03-fail-oom.sh 2>/dev/null)
if [ -n "${JID:-}" ]; then
    ST=$(wait_job "$JID" 180)
    case "$ST" in
        OUT_OF_ME*|FAILED*) ok "Màn 4b (OOM)" "job \`$JID\` bị chặn RAM (state=\`$ST\`)" ;;
        *) warn "Màn 4b (OOM)" "state=\`$ST\` — cgroup không chặn RAM. Bỏ phần chạy lệnh, chỉ chiếu bảng đối chiếu" ;;
    esac
else
    bad "Màn 4b (OOM)" "không nộp được job"
fi

# ----------------------------------------------------------- Màn 5 job array
JID=$(sbatch --parsable --array=1-4%2 --time=00:03:00 \
      --output=logs/verify-arr-%A_%a.out --wrap='echo task=$SLURM_ARRAY_TASK_ID' 2>/dev/null)
if [ -n "${JID:-}" ]; then
    wait_job "$JID" 300 >/dev/null
    N=$(ls logs/verify-arr-"${JID}"_*.out 2>/dev/null | wc -l)
    if [ "$N" -eq 4 ]; then
        ok "Màn 5 (job array)" "4/4 task hoàn thành, throttle \`%2\` hoạt động"
    else
        bad "Màn 5 (job array)" "chỉ thấy $N/4 file output"
    fi
else
    bad "Màn 5 (job array)" "không nộp được array"
fi

# -------------------------------------------- Màn 6 checkpoint + requeue ⭐⭐
rm -f results/ckpt.json
JID=$(sbatch --parsable scripts/08-train-ckpt.sh 2>/dev/null)
if [ -n "${JID:-}" ]; then
    LOG="logs/ckpt-$JID.out"
    for _ in $(seq 1 90); do          # tối đa ~4.5 phút
        sleep 3
        [ "$(count_in 'Lần chạy #' "$LOG")" -ge 2 ] && break
    done
    RUNS=$(count_in 'Lần chạy #' "$LOG")
    CKPT=$(count_in '\[ckpt\]'     "$LOG")
    RESUME=$(count_in '\[resume\]' "$LOG")

    if [ "$RUNS" -ge 2 ] && [ "$RESUME" -ge 1 ]; then
        ok "Màn 6 (requeue) ⭐⭐" "đã lưu checkpoint, requeue và resume — $RUNS lượt chạy trong \`$LOG\`"
    elif [ "$CKPT" -ge 1 ]; then
        bad "Màn 6 (requeue) ⭐⭐" "checkpoint lưu được nhưng KHÔNG requeue — kiểm tra \`JobRequeue=1\`, xem §2.3 RUNBOOK"
    else
        bad "Màn 6 (requeue) ⭐⭐" "không bắt được SIGUSR1 — kiểm tra cụm có hỗ trợ \`--signal=B:USR1\` không"
    fi
    scancel "$JID" 2>/dev/null
else
    bad "Màn 6 (requeue) ⭐⭐" "không nộp được job"
fi
rm -f results/ckpt.json

# -------------------------------------------------------------- Màn 7 đa GPU
if srun --time=00:02:00 python3 -c "import torch" 2>/dev/null; then
    ok "Màn 7 (PyTorch)" "có sẵn trong môi trường job"
    if srun --time=00:02:00 --gres=gpu:1 python3 -c \
         "import torch,sys; sys.exit(0 if torch.cuda.is_available() else 1)" 2>/dev/null; then
        ok "Màn 7 (CUDA)" "CUDA khả dụng — chạy được \`scripts/09-ddp.sh\`"
    else
        warn "Màn 7 (CUDA)" "không có CUDA thật — đổi backend \`nccl\`→\`gloo\`, hoặc bỏ Màn 7"
    fi
else
    warn "Màn 7 (PyTorch)" "không có PyTorch — bỏ Màn 7, hoặc cài vào môi trường job"
fi

# ---------------------------------------------------- Màn 8 gắn vào job chạy
JID=$(sbatch --parsable --time=00:03:00 --output=logs/verify-att-%j.out --wrap='sleep 90' 2>/dev/null)
if [ -n "${JID:-}" ]; then
    for _ in $(seq 1 20); do
        [ "$(squeue -h -j "$JID" -o '%T' 2>/dev/null)" = "RUNNING" ] && break
        sleep 3
    done
    if timeout 60 srun --jobid="$JID" --overlap hostname >/dev/null 2>&1; then
        ok "Màn 8 (--overlap)" "gắn được vào job đang chạy"
    elif timeout 60 srun --jobid="$JID" hostname >/dev/null 2>&1; then
        warn "Màn 8 (--overlap)" "chỉ chạy khi BỎ cờ \`--overlap\` (SLURM cũ) — sửa lời dẫn Màn 8"
    else
        warn "Màn 8 (--overlap)" "không gắn được vào job đang chạy — bỏ phần này"
    fi
    scancel "$JID" 2>/dev/null
else
    bad "Màn 8 (--overlap)" "không nộp được job nền"
fi

# --------------------------------------------------- Màn tùy chọn dependency
A=$(sbatch --parsable --time=00:02:00 --output=/dev/null --wrap='sleep 5' 2>/dev/null)
B=$(sbatch --parsable --dependency=afterok:"${A:-1}" --time=00:02:00 \
     --output=/dev/null --wrap='true' 2>/dev/null)
if [ -n "${B:-}" ]; then
    ST=$(wait_job "$B" 150)
    case "$ST" in
        COMPLETED*) ok   "Màn tùy chọn (dependency)" "chuỗi \`afterok\` chạy đúng thứ tự" ;;
        *)          warn "Màn tùy chọn (dependency)" "nộp được nhưng state cuối = \`$ST\`" ;;
    esac
else
    warn "Màn tùy chọn (dependency)" "không nộp được chuỗi phụ thuộc"
fi

# ----------------------------------------------------------------- tổng kết
say ""
say "## Tổng kết"
say ""
say "| Kết quả | Số lượng |"
say "|---|---|"
say "| ✅ Đạt | $PASS |"
say "| ⚠️ Cảnh báo — có phương án thay thế | $WARN |"
say "| ❌ Hỏng | $FAIL |"
say ""
if [ "$FAIL" -eq 0 ]; then
    say "**Sẵn sàng demo.** Đọc lại các mục ⚠️ để biết cần điều chỉnh lời dẫn ở đâu."
else
    say "**Chưa sẵn sàng.** Xử lý các mục ❌ trước, rồi chạy lại \`bash setup/verify.sh\`."
    say "Xem bảng sự cố ở cuối \`KICH-BAN.md\` và \`setup/SETUP-RUNBOOK.md\`."
fi

# Dọn file tạm do chính quá trình kiểm tra sinh ra
rm -f logs/verify-*.out results/ckpt.json

printf '\nBáo cáo đã ghi vào %s\n' "$REPORT"
[ "$FAIL" -eq 0 ]
