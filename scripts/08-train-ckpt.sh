#!/bin/bash
#SBATCH --job-name=train-ckpt
#SBATCH --output=logs/ckpt-%j.out
#SBATCH --gres=gpu:1
#SBATCH --cpus-per-task=4
#SBATCH --mem=8G
#SBATCH --time=00:01:30           # cố tình ngắn để thấy cơ chế hoạt động
#SBATCH --signal=B:USR1@30        # báo trước 30s khi sắp hết giờ
#SBATCH --requeue                 # cho phép job được đưa lại vào hàng đợi
#SBATCH --open-mode=append        # KHÔNG ghi đè log khi chạy lại

echo "===== Lần chạy #${SLURM_RESTART_COUNT:-0} | job $SLURM_JOB_ID | $(date +%T) ====="

# Khi SLURM báo sắp hết giờ: bảo tiến trình con lưu checkpoint, rồi xin chạy lại
checkpoint_and_requeue() {
    echo "[$(date +%T)] Sắp hết giờ -> yêu cầu lưu checkpoint"
    kill -USR1 "$PY_PID" 2>/dev/null
    wait "$PY_PID"
    echo "[$(date +%T)] Đưa job trở lại hàng đợi"
    scontrol requeue "$SLURM_JOB_ID"
    exit 0
}
trap checkpoint_and_requeue USR1

# Chạy nền + wait: bắt buộc, nếu không trap sẽ chỉ chạy sau khi python kết thúc
python3 scripts/train_ckpt.py &
PY_PID=$!
wait "$PY_PID"
