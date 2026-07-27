#!/bin/bash
#SBATCH --job-name=timeout-demo
#SBATCH --output=logs/timeout-%j.out
#SBATCH --time=00:00:20          # <-- CỐ TÌNH đặt quá ngắn
#SBATCH --mem=256M

echo "Job này cần 120 giây nhưng chỉ xin 20 giây..."
sleep 120
echo "Dòng này sẽ KHÔNG BAO GIỜ được in ra."
