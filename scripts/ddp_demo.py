#!/usr/bin/env python3
"""DDP tối giản: mỗi rank giữ 1 GPU, all_reduce để chứng minh chúng nói chuyện được."""
import os, socket
import torch
import torch.distributed as dist

dist.init_process_group(backend="nccl")
rank       = dist.get_rank()
world_size = dist.get_world_size()
local_rank = int(os.environ["LOCAL_RANK"])

torch.cuda.set_device(local_rank)
gpu_name = torch.cuda.get_device_name(local_rank)

# Mỗi rank góp giá trị = rank của mình; tổng phải bằng 0+1+...+(world_size-1)
t = torch.tensor([float(rank)], device=f"cuda:{local_rank}")
dist.all_reduce(t, op=dist.ReduceOp.SUM)
expected = world_size * (world_size - 1) / 2

print(
    f"rank {rank}/{world_size} | local_rank {local_rank} | "
    f"{socket.gethostname()} | {gpu_name} | "
    f"all_reduce = {t.item():.0f} (đúng: {expected:.0f})",
    flush=True,
)

dist.destroy_process_group()
