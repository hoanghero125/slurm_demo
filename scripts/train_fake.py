#!/usr/bin/env python3
"""Giả lập một job huấn luyện — chạy vài giây rồi ghi kết quả ra JSON."""
import argparse, json, os, random, time

ap = argparse.ArgumentParser()
ap.add_argument("--lr", type=float, required=True)
ap.add_argument("--bs", type=int, required=True)
args = ap.parse_args()

# Giả lập thời gian huấn luyện
duration = random.uniform(8, 20)
print(f"  training... (~{duration:.1f}s)", flush=True)
time.sleep(duration)

# "Accuracy" giả: đạt đỉnh quanh lr=0.001, bs=64
acc = 0.92 - abs(args.lr - 0.001) * 8 - abs(args.bs - 64) / 400
acc += random.uniform(-0.01, 0.01)
acc = round(max(0.0, min(1.0, acc)), 4)

os.makedirs("results", exist_ok=True)
task_id = os.environ.get("SLURM_ARRAY_TASK_ID", "0")
with open(f"results/{int(task_id):02d}.json", "w") as f:
    json.dump({"lr": args.lr, "bs": args.bs, "acc": acc}, f)

print(f"  done -> acc={acc}")
