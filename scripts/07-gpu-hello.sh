#!/bin/bash
#SBATCH --job-name=gpu-hello
#SBATCH --output=logs/gpu-hello-%j.out
#SBATCH --gres=gpu:1              # hoặc --gpus=1 trên SLURM mới
#SBATCH --cpus-per-task=4
#SBATCH --mem=16G
#SBATCH --time=00:05:00

echo "=================================================="
echo " Node                 : $(hostname)"
echo " CUDA_VISIBLE_DEVICES : $CUDA_VISIBLE_DEVICES"
echo " SLURM_JOB_GPUS       : $SLURM_JOB_GPUS"
echo " CPU được cấp         : $SLURM_CPUS_PER_TASK"
echo "=================================================="

echo
echo "--- nvidia-smi CHỈ thấy GPU được cấp cho job này ---"
nvidia-smi --query-gpu=index,name,memory.total --format=csv

echo
echo "--- PyTorch nhìn thấy gì ---"
python3 - << 'PY'
import os, torch
n = torch.cuda.device_count()
print(f"torch.cuda.device_count() = {n}")
for i in range(n):
    print(f"  cuda:{i} -> {torch.cuda.get_device_name(i)}")
print()
print("Chú ý: dù SLURM cấp GPU vật lý số mấy, trong job nó LUÔN là cuda:0.")
print("=> Không bao giờ hardcode 'cuda:3'. Không bao giờ tự set CUDA_VISIBLE_DEVICES.")
PY
