#!/usr/bin/env python3
"""ml_quality.py -- parse the sampled-generation capture (receipts/gen_fixed_sampled.log)
into the quality receipts (receipts/ml_quality.env). Numbers are measured, never typed:
the capture is produced by scripts/ml_capture_suites.sh, this script only reads it.

Metrics per the owner's checklist:
  out-of-vocab ids   generated ids outside [0, VOCAB-1]      (must be 0)
  repetition-heavy   stories whose longest repeated 6-gram run covers > 40% of tokens
  distinct-2         distinct bigrams / total bigrams, averaged over stories
  eos                stories that stopped on EOS before max_new

Usage: scripts/ml_quality.py [capture.log]
"""
import re
import sys
from pathlib import Path

VOCAB = 729
REPEAT_WINDOW = 6
REPEAT_FRACTION = 0.40


def stories(path):
    txt = Path(path).read_text()
    blocks = re.split(r"^--- seed=(\d+)(?: prompt: .*?)? ---$", txt, flags=re.M)
    out = []
    for i in range(1, len(blocks), 2):
        seed = int(blocks[i])
        body = blocks[i + 1]
        ids_line = re.search(r"^ids ([\d ]+)$", body, flags=re.M)
        if not ids_line:
            continue
        ids = [int(x) for x in ids_line.group(1).split()]
        # generated ids are everything after the prompt; the header gives prompt_tokens
        ptok = re.search(r"prompt_tokens (\d+)", body)
        gen = ids[int(ptok.group(1)):] if ptok else []
        eos = re.search(r" eos 1 ", body) is not None
        out.append({"seed": seed, "gen": gen, "eos": eos})
    return out


def longest_repeat_run(gen, w=REPEAT_WINDOW):
    """fraction of generated tokens covered by the longest repeated w-gram run"""
    best = 0
    counts = {}
    total = 0
    for i in range(len(gen) - w):
        g = tuple(gen[i : i + w])
        c = counts.get(g, 0) + 1
        counts[g] = c
        total += 1
        if c >= 2:
            best += 1
    return (best / total) if total else 0.0


def distinct2(gen):
    if len(gen) < 2:
        return 0.0
    bg = [tuple(gen[i : i + 2]) for i in range(len(gen) - 1)]
    return len(set(bg)) / len(bg)


def main():
    path = sys.argv[1] if len(sys.argv) > 1 else "/Users/playra/golden-chain-igla-task/receipts/gen_fixed_sampled.log"
    st = stories(path)
    if not st:
        print(f"BLOCKED: no stories parsed from {path}", file=sys.stderr)
        sys.exit(1)
    n = len(st)
    total_ids = sum(len(s["gen"]) for s in st)
    oov = sum(1 for s in st for t in s["gen"] if t < 0 or t >= VOCAB)
    rep = sum(1 for s in st if longest_repeat_run(s["gen"]) > REPEAT_FRACTION)
    d2 = sum(distinct2(s["gen"]) for s in st) / n
    eos = sum(1 for s in st if s["eos"])
    out = {
        "ML_GEN_STORIES": str(n),
        "ML_GEN_IDS": str(total_ids),
        "ML_GEN_OUT_OF_VOCAB": str(oov),
        "ML_GEN_REPEAT": f"{rep}",
        "ML_GEN_REPEAT_PCT": f"{100.0 * rep / n:.0f}%",
        "ML_GEN_DISTINCT2": f"{d2:.3f}",
        "ML_GEN_EOS": f"{eos}",
        "ML_GEN_EOS_PCT": f"{100.0 * eos / n:.0f}%",
    }
    dest = Path(__file__).resolve().parent.parent / "receipts" / "ml_quality.env"
    dest.parent.mkdir(parents=True, exist_ok=True)
    dest.write_text(
        "# receipts/ml_quality.env -- MEASURED by scripts/ml_quality.py from\n"
        "# receipts/gen_fixed_sampled.log (capture: scripts/ml_capture_suites.sh). Never hand-edited.\n"
        + "\n".join(f"{k}={v}" for k, v in out.items())
        + "\n"
    )
    print(f"OK: wrote {dest}")
    for k, v in out.items():
        print(f"  {k}={v}")


if __name__ == "__main__":
    main()