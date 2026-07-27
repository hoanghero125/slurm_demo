#!/usr/bin/env python3
"""Giả lập vòng huấn luyện có checkpoint, biết lắng nghe SIGUSR1 để lưu và thoát."""
import json, os, signal, sys, time

CKPT = "results/ckpt.json"
TOTAL_EPOCHS = 30

state = {"epoch": 0, "best_acc": 0.0}
if os.path.exists(CKPT):
    with open(CKPT) as f:
        state = json.load(f)
    print(f"[resume] Tìm thấy checkpoint -> tiếp tục từ epoch {state['epoch']}", flush=True)
else:
    print("[start]  Không có checkpoint -> huấn luyện từ đầu", flush=True)

_should_stop = False
def _on_usr1(signum, frame):
    global _should_stop
    _should_stop = True
    print("[signal] Nhận SIGUSR1, sẽ lưu sau khi xong epoch hiện tại", flush=True)

signal.signal(signal.SIGUSR1, _on_usr1)

def save():
    os.makedirs("results", exist_ok=True)
    with open(CKPT, "w") as f:
        json.dump(state, f)
    print(f"[ckpt]   Đã lưu tại epoch {state['epoch']}", flush=True)

while state["epoch"] < TOTAL_EPOCHS:
    time.sleep(3)                      # giả lập 1 epoch
    state["epoch"] += 1
    state["best_acc"] = round(0.5 + 0.4 * state["epoch"] / TOTAL_EPOCHS, 4)
    print(f"  epoch {state['epoch']:>2}/{TOTAL_EPOCHS}  acc={state['best_acc']}", flush=True)

    if _should_stop:
        save()
        sys.exit(0)                    # thoát sạch, job script sẽ requeue

print(f"[done]   Hoàn tất {TOTAL_EPOCHS} epoch, acc cuối = {state['best_acc']}", flush=True)
if os.path.exists(CKPT):
    os.remove(CKPT)
