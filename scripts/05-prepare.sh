#!/bin/bash
#SBATCH --job-name=prepare
#SBATCH --output=logs/prepare-%j.out
#SBATCH --cpus-per-task=1
#SBATCH --mem=256M
#SBATCH --time=00:02:00

echo "[PREPARE] Dọn kết quả cũ và chuẩn bị dữ liệu..."
rm -f results/*.json
mkdir -p results
sleep 10
echo "[PREPARE] Xong lúc $(date '+%H:%M:%S')"
