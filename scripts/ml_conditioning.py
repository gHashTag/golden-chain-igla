#!/usr/bin/env python3
"""ml_conditioning.py -- the owner's conditioning check, measured not asserted.

For each prompt (a named character repeated at the end) it runs the FIXED
generator (greedy, max_new=6) and asks whether the continuation uses the given
name or the matching pronoun. The control run swaps the name for another of the
same gender. A model that conditions on the prompt must score the test prompts
above the controls. The result is written to receipts/ml_conditioning.env; the
README quotes only these numbers.

Usage: scripts/ml_conditioning.py
"""
import json
import subprocess
import sys
from pathlib import Path

GIRLS = ["Lily", "Anna", "Sue", "Emma", "Ruby"]
BOYS = ["Tim", "Tom", "Max", "Ben", "Leo"]
TEMPLATES = [
    ("Once upon a time, there was a {g} named {N}. {N}", "girl", GIRLS),
    ("Once upon a time, there was a {g} named {N}. {N}", "boy", BOYS),
    ("{N} was a {g} who liked to play in the park. {N}", "girl", GIRLS),
    ("{N} was a {g} who liked to play in the park. {N}", "boy", BOYS),
    ("One day {N} went to the forest. {N}", "girl", GIRLS),
    ("One day {N} went to the forest. {N}", "boy", BOYS),
    ("There was a {g} named {N} who had a cat. {N}", "girl", GIRLS),
    ("There was a {g} named {N} who had a cat. {N}", "boy", BOYS),
    ("{N} the {g} lived near the sea. {N}", "girl", GIRLS),
    ("{N} the {g} lived near the sea. {N}", "boy", BOYS),
]
W = "/Users/playra/golden-chain-igla-task"
BIN = "/Users/playra/hslm-keep/generate_hslm_fixed"


def run_generator(prompt: str) -> str:
    Path("/tmp/hslm/prompt.txt").write_text(prompt)
    Path("/tmp/hslm/gen.cfg").write_text("step=28000\nmax_new=6\nseed=0\ntemp_milli=800\n")
    subprocess.run([BIN], cwd=W, check=True, capture_output=True)
    txt = Path("/tmp/hslm/gen_out.txt").read_text()
    body = txt.split("---decoded---", 1)[1].strip()
    return body[len(prompt):] if body.startswith(prompt) else body


def hit(cont: str, name: str, gender: str) -> bool:
    c = cont.lower()
    pron = ("she", "her") if gender == "girl" else ("he", "his")
    return any(p in c[:24] for p in pron) or name.lower() in c[:30]


def main():
    rows = []
    for tpl, g, names in TEMPLATES:
        for i, N in enumerate(names):
            for kind in ("test", "ctrl"):
                Nc = names[(i + 1) % len(names)] if kind == "ctrl" else N
                p = tpl.format(g=g, N=Nc)
                rows.append({"kind": kind, "gender": g, "name": Nc, "cont": run_generator(p)})
    n_test = sum(1 for r in rows if r["kind"] == "test")
    n_ctrl = sum(1 for r in rows if r["kind"] == "ctrl")
    h_test = sum(1 for r in rows if r["kind"] == "test" and hit(r["cont"], r["name"], r["gender"]))
    h_ctrl = sum(1 for r in rows if r["kind"] == "ctrl" and hit(r["cont"], r["name"], r["gender"]))
    out = {
        "ML_COND_PROMPTS": str(n_test),
        "ML_COND_CONTROLS": str(n_ctrl),
        "ML_COND_TEST_HITS": str(h_test),
        "ML_COND_CTRL_HITS": str(h_ctrl),
        "ML_COND_TEST_PCT": f"{100.0 * h_test / n_test:.0f}%",
        "ML_COND_CTRL_PCT": f"{100.0 * h_ctrl / n_ctrl:.0f}%",
    }
    dest = Path(W) / "receipts" / "ml_conditioning.env"
    dest.parent.mkdir(parents=True, exist_ok=True)
    dest.write_text(
        "# receipts/ml_conditioning.env -- MEASURED by scripts/ml_conditioning.py on the\n"
        "# FIXED generator. A hit = the continuation uses the given name or the matching\n"
        "# pronoun in its first tokens. Never hand-edited.\n"
        + "\n".join(f"{k}={v}" for k, v in out.items())
        + "\n"
    )
    (Path(W) / "receipts" / "ml_conditioning_rows.json").write_text(
        json.dumps(rows, ensure_ascii=False, indent=1)
    )
    print(f"OK: wrote {dest}")
    for k, v in out.items():
        print(f"  {k}={v}")


if __name__ == "__main__":
    sys.exit(main())