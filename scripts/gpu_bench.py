#!/usr/bin/env python3
"""GPU throughput benchmark for the T27 2.13M-param model on w3070 (RTX 3070 Laptop).

Measures: pure CUDA matmul/attention-equivalent throughput for 100 steps,
plus end-to-end training step (forward+backward+optimizer) with a realistic
batch size. Compares to Mac CPU s/step of 7.6-16.7.

Usage: python3 gpu_bench.py
"""
import time
import torch
import torch.nn as nn

# ---- Model mirroring train_hslm: ~2.13M params (see .state header) ----
# A small transformer-ish block: embed + N layers of self-attn + MLP.
class Block(nn.Module):
    def __init__(self, d=384, heads=6, mlp=1536, dropout=0.1):
        super().__init__()
        self.ln1 = nn.LayerNorm(d)
        self.attn = nn.MultiheadAttention(d, heads, dropout=dropout, batch_first=True)
        self.ln2 = nn.LayerNorm(d)
        self.mlp = nn.Sequential(nn.Linear(d, mlp), nn.GELU(), nn.Linear(mlp, d))
        self.drop = nn.Dropout(dropout)

    def forward(self, x):
        h = self.ln1(x)
        a, _ = self.attn(h, h, h, need_weights=False)
        x = x + self.drop(a)
        x = x + self.drop(self.mlp(self.ln2(x)))
        return x

class TinyLM(nn.Module):
    def __init__(self, vocab=8192, d=384, layers=6, heads=6, max_len=256, mlp=1536):
        super().__init__()
        self.tok = nn.Embedding(vocab, d)
        self.pos = nn.Embedding(max_len, d)
        self.blocks = nn.ModuleList([Block(d, heads, mlp) for _ in range(layers)])
        self.lnf = nn.LayerNorm(d)
        self.head = nn.Linear(d, vocab, bias=False)
        self.head.weight = self.tok.weight  # weight tying
        self.max_len = max_len

    def forward(self, idx):
        B, T = idx.shape
        pos = torch.arange(T, device=idx.device).unsqueeze(0)
        x = self.tok(idx) + self.pos(pos)
        for b in self.blocks:
            x = b(x)
        return self.head(self.lnf(x))

def count_params(m):
    return sum(p.numel() for p in m.parameters())

def main():
    torch.manual_seed(0)
    dev = "cuda" if torch.cuda.is_available() else "cpu"
    print(f"device: {dev}")
    if dev == "cuda":
        print("gpu:", torch.cuda.get_device_name(0))
        print("cuda:", torch.version.cuda, "| torch:", torch.__version__)

    model = TinyLM().to(dev)
    print(f"params: {count_params(model):,}")

    # 100 steps of batch 32 x seq 256, Adam, cross-entropy
    B, T, STEPS = 32, 256, 100
    opt = torch.optim.AdamW(model.parameters(), lr=3e-4)
    crit = nn.CrossEntropyLoss()

    # warmup
    idx = torch.randint(0, 8192, (B, T), device=dev)
    tgt = torch.randint(0, 8192, (B, T), device=dev)
    for _ in range(5):
        out = model(idx)
        loss = crit(out.view(-1, 8192), tgt.view(-1))
        opt.zero_grad(); loss.backward(); opt.step()
    if dev == "cuda":
        torch.cuda.synchronize(); torch.cuda.reset_peak_memory_stats()

    t0 = time.perf_counter()
    for _ in range(STEPS):
        out = model(idx)
        loss = crit(out.view(-1, 8192), tgt.view(-1))
        opt.zero_grad(); loss.backward(); opt.step()
    if dev == "cuda":
        torch.cuda.synchronize()
    dt = time.perf_counter() - t0

    per_step = dt / STEPS
    print(f"\n--- 100-step benchmark (B={B}, T={T}) ---")
    print(f"time for 100 steps: {dt:.2f}s")
    print(f"per step: {per_step*1000:.1f} ms")
    print(f"steps/sec: {STEPS/dt:.2f}")
    print(f"tokens/sec: {B*T*STEPS/dt:.0f}")

    # step time for the full 28000-step workload context
    print(f"\nif 28000 steps at this rate: {per_step*28000/60:.1f} min")

if __name__ == "__main__":
    main()