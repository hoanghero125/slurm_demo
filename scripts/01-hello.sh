#!/bin/bash
#SBATCH --job-name=hello
#SBATCH --output=logs/hello-%j.out
#SBATCH --error=logs/hello-%j.err
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=2
#SBATCH --mem=512M
#SBATCH --time=00:02:00

echo "==================================="
echo " Job ID       : $SLURM_JOB_ID"
echo " Job name     : $SLURM_JOB_NAME"
echo " Node         : $(hostname)"
echo " Partition    : $SLURM_JOB_PARTITION"
echo " CPUs cấp phát: $SLURM_CPUS_PER_TASK"
echo " Thư mục nộp  : $SLURM_SUBMIT_DIR"
echo "==================================="
echo "Bắt đầu: $(date '+%H:%M:%S')"

# Giả lập công việc tính toán
for i in $(seq 1 6); do
    echo "  ... bước $i/6"
    sleep 5
done

echo "Kết thúc: $(date '+%H:%M:%S')"
