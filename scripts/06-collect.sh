#!/bin/bash
#SBATCH --job-name=collect
#SBATCH --output=logs/collect-%j.out
#SBATCH --cpus-per-task=1
#SBATCH --mem=256M
#SBATCH --time=00:02:00

echo "[COLLECT] Tổng hợp kết quả từ results/"
python3 - << 'PY'
import json, glob
rows = [json.load(open(f)) for f in sorted(glob.glob("results/*.json"))]
rows.sort(key=lambda r: -r["acc"])
print(f"{'rank':<6}{'lr':<10}{'batch':<8}{'acc':<8}")
print("-" * 32)
for i, r in enumerate(rows, 1):
    print(f"{i:<6}{r['lr']:<10}{r['bs']:<8}{r['acc']:<8}")
if rows:
    b = rows[0]
    print(f"\n>>> Cấu hình tốt nhất: lr={b['lr']}, batch={b['bs']}, acc={b['acc']}")
PY
