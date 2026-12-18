#!/usr/bin/env python3
"""ml_baselines.py -- measure the n-gram baselines on valid.tok with the SAME yardstick
the eval binary uses (243 windows, start k*((N-28)//243), the last position of each
window), and write receipts/ml_baselines.env. Numbers are measured here, never typed.

Usage: scripts/ml_baselines.py [valid.tok]
"""
import collections
import math
import struct
import sys
from pathlib import Path

VOCAB = 729
WINDOWS = 243
CONTEXT = 28  # 27 inputs + 1 target


def load_tokens(path):
    raw = Path(path).read_bytes()
    n = struct.unpack("<I", raw[8:12])[0]
    return list(struct.unpack("<%dH" % n, raw[12 : 12 + 2 * n]))


def window_starts(n):
    stride = (n - CONTEXT) // WINDOWS
    return [k * stride for k in range(WINDOWS)]


def ce(prob):
    return -math.log(max(prob, 1e-300))


def main():
    path = sys.argv[1] if len(sys.argv) > 1 else "/Users/playra/hslm-keep/valid.tok"
    toks = load_tokens(path)
    n = len(toks)
    starts = window_starts(n)

    # unigram counts over the whole file (add-1 smoothing)
    uni = collections.Counter(toks)
    total = float(n)
    # bigram counts only where the pair sits inside one of the scored windows
    bi = collections.Counter()
    ctx_uni = collections.Counter()
    for s in starts:
        w = toks[s : s + CONTEXT]
        for i in range(CONTEXT - 1):
            bi[(w[i], w[i + 1])] += 1
            ctx_uni[w[i]] += 1

    s_uni = s_bi = s_int = 0.0
    V = float(VOCAB)
    for s in starts:
        w = toks[s : s + CONTEXT]
        for i in range(CONTEXT - 1):
            a, b = w[i], w[i + 1]
            pu = (uni[b] + 1.0) / (total + V)
            pb = (bi[(a, b)] + 0.1) / (ctx_uni[a] + 0.1 * V)  # small backoff floor
            pi = 0.8 * pb + 0.2 * pu
            s_uni += ce(pu)
            s_bi += ce(pb)
            s_int += ce(pi)
    cnt = float(len(starts) * (CONTEXT - 1))
    u = s_uni / cnt
    b = s_bi / cnt
    i = s_int / cnt

    out = {
        "ML_BASE_UNIGRAM_LOSS": f"{u:.4f}",
        "ML_BASE_UNIGRAM_PPL": f"{math.exp(u):.2f}",
        "ML_BASE_BIGRAM_LOSS": f"{b:.4f}",
        "ML_BASE_BIGRAM_PPL": f"{math.exp(b):.2f}",
        "ML_BASE_INTERP_LOSS": f"{i:.4f}",
        "ML_BASE_INTERP_PPL": f"{math.exp(i):.2f}",
        "ML_BASE_WINDOWS": str(WINDOWS),
    }
    dest = Path(__file__).resolve().parent.parent / "receipts" / "ml_baselines.env"
    dest.parent.mkdir(parents=True, exist_ok=True)
    dest.write_text(
        "# receipts/ml_baselines.env -- MEASURED by scripts/ml_baselines.py on valid.tok;\n"
        "# same windows and last-position yardstick as the eval binary. Never hand-edited.\n"
        + "\n".join(f"{k}={v}" for k, v in out.items()) + "\n"
    )
    print(f"OK: wrote {dest}")
    for k, v in out.items():
        print(f"  {k}={v}")


if __name__ == "__main__":
    main()