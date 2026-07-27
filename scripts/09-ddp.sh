#!/bin/bash
#SBATCH --job-name=ddp
#SBATCH --output=logs/ddp-%j.out
#SBATCH --nodes=1
#SBATCH --ntasks-per-node=1       # 1 task/node, torchrun tự spawn theo GPU
#SBATCH --gres=gpu:2
#SBATCH --cpus-per-task=8
#SBATCH --mem=32G
#SBATCH --time=00:10:00

GPUS_PER_NODE=2

# Rank 0 phải biết địa chỉ để các rank khác kết nối vào
export MASTER_ADDR=$(scontrol show hostnames "$SLURM_JOB_NODELIST" | head -n1)
export MASTER_PORT=$((20000 + SLURM_JOB_ID % 20000))   # tránh đụng port
export OMP_NUM_THREADS=$SLURM_CPUS_PER_TASK

echo "MASTER = $MASTER_ADDR:$MASTER_PORT | nodes=$SLURM_NNODES | gpu/node=$GPUS_PER_NODE"

srun torchrun \
    --nnodes="$SLURM_NNODES" \
    --nproc_per_node="$GPUS_PER_NODE" \
    --rdzv_backend=c10d \
    --rdzv_endpoint="$MASTER_ADDR:$MASTER_PORT" \
    scripts/ddp_demo.py
