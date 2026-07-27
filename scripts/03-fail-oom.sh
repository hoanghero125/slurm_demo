#!/bin/bash
#SBATCH --job-name=oom-demo
#SBATCH --output=logs/oom-%j.out
#SBATCH --mem=100M               # <-- CỐ TÌNH xin quá ít RAM
#SBATCH --time=00:02:00

echo "Xin 100MB RAM, nhưng sẽ cấp phát 600MB..."
python3 -c "
import sys
buf = bytearray(600 * 1024 * 1024)
buf[0] = 1; buf[-1] = 1
print('Đã cấp phát 600MB thành công')
"
echo "Exit code: $?"
