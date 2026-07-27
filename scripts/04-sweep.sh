#!/bin/bash
#SBATCH --job-name=sweep
#SBATCH --output=logs/sweep-%A_%a.out
#SBATCH --array=1-8%4            # 8 task, tối đa 4 chạy song song
#SBATCH --cpus-per-task=1
#SBATCH --mem=256M
#SBATCH --time=00:05:00

# Đọc dòng thứ SLURM_ARRAY_TASK_ID trong file tham số
PARAM=$(sed -n "${SLURM_ARRAY_TASK_ID}p" scripts/params.txt)
read -r LR BS <<< "$PARAM"

echo "[task ${SLURM_ARRAY_TASK_ID}/${SLURM_ARRAY_TASK_COUNT}] node=$(hostname) lr=${LR} batch=${BS}"
python3 scripts/train_fake.py --lr "$LR" --bs "$BS"
