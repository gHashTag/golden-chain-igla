# Handoff: IGLA-Coder pilot, TRI CLAW, t27 — state at 2026-09-24 10:40 UTC

This file carries one long working session (2026-09-23 19:00 → 2026-09-24
10:40 UTC) into a new chat. Read it top to bottom once. Numbers are copied from
the files named next to them; recheck anything that moves (pods, balance).

**No secrets are in this file, the repo or the archive.** The RunPod API key
(account suffix `…1lan`), the GitHub tokens and the pod SSH private key live
only on the owner's machines. Ask the owner for them; never write them to disk
or git (standing rule of the owner).

## 0. Addendum 2026-09-30 (t27 selfcheck week, after this handoff was written)

This handoff describes state at 2026-09-24. Since then the t27 coding work
moved fast; the CURRENT state lives in (read in this order):

- `research/REPAIR_BODY_2026-09-29.md` — codegen taxonomy, repair_body lever
  (paired-causal +1/30 at budget 15), seed discipline, early-abort verdict
- `research/NOREPEAT_AB_2026-09-29.md`, `research/RESCORING_COUNTERFACTUAL_2026-09-29.md`
  — the dead-lever register (no-repeat, NLL selection; budget plateaus ~15)
- memory `tc-selfcheck-loop.md` + skill `paired-ab-tiny-model` — the paired
  A/B protocol (SC_SEED) and the four neutral levers; the wall at 9M is
  SEMANTIC REACH
- tri: `tc-t27selfcheck` (SC_* knobs incl. SC_REPAIR/SC_EARLY/SC_POOL/
  SC_SEED), `tc-taxonomy`, `tc-pair` (new 2026-09-30), `tc-rounds`, `tc-draft`

Hard rules from section 5 still stand; nothing was published without the
owner's yes; no pods were harmed (all work local CPU, LEDGER clean).

## 1. Who, what, where

- **Owner:** Dmitrii Vasilev (GitHub gHashTag). Writes in Russian; answer in
  Russian. Values honesty over optimism: retract wrong claims openly.
- **This repo:** `gHashTag/igla-coder-gpu` (private). Local copy on the MacBook
  Pro M1 Pro: `~/Desktop/PROJECTS/CLAUDE/igla-coder-gpu`.
- **Two computers.** This session ran on the **MacBook Pro 14" M1 Pro
  (MacBookPro18,3)**. The **AX7203 board is plugged into a different
  computer** (the owner's). See section 7.
- **Related repos:** gHashTag/t27 (the .t27 spec language, `t27c`),
  gHashTag/trinity-fpga (FPGA formats, conformance, AX7203 fleet docs:
  `docs/TRI_NET_HANDOFF.md`), gHashTag/tri-net (mesh, compute receipts),
  gHashTag/trinity (site source `apps/website/`), gHashTag/ghashtag.github.io
  (t27.ai static pages and blog).

## 2. What the owner asked, and where each stands

| # | Request (owner's words, short) | Status |
|---|---|---|
| 1 | Cost to train Trinity/IGLA on RunPod | answered (pilot $300-600, spec $2-3.5K, scale-up $5-33K) |
| 2 | Check 12 RunPod keys, top up if small | done; no top-up made (payments need explicit OK, never enter card data) |
| 3 | Spend the ~$155 usefully, "делай все по шагам... действуй" | 6-step pilot approved and running (section 3) |
| 4 | CPU training + Z[phi] study, literature | `research/CPU_TRAINING_STUDY.md`, `research/cpu/` |
| 5 | Run the 3 multiplier-free experiments | done: `research/MULTIPLIER_FREE.md` |
| 6 | Full FPGA report: train + infer on FPGA, deep literature | `research/FPGA_STRATEGY.md` |
| 7 | Extend openXC7 with Hans for DDR3 | in strategy §4: LiteDRAM/UberDDR3, MIG is impossible (PHASER) |
| 8 | Commercial product from the TNF "advantage" | strategy §6-7; TNF claims partly withdrawn (section 5) |
| 9 | New paper: 8-bit training TNF8 vs FP8; radio DSP TNF16 vs FP16 | **withdrawn before spending**: `research/EIGHT_BIT_NOTE.md` |
| 10 | All competitors for product C | strategy §6; agent reports in `research/sources/` |
| 11 | Agent network of FPGAs, rewards, firmware, one product | strategy §5, `research/agent_network_calc.py` |
| 12 | Improve t27.ai main page + new blog post | drafts only: `research/site/` — **not published, needs the owner's yes** |
| 13 | IGLA should write t27 specs; inventory of unfinished work | `research/T27_BENCH.md` (inventory + benchmark + results) |
| 14 | "да запускай" TRI CLAW model; board on USB | tc model running (section 3); board on the other computer (section 7) |

Open questions to the owner (asked, not answered yet):
- publish the site block and blog post as drafted, or edit first?
- make this repo public so the site can link to it?

Owner decisions recorded:
- **TRI CLAW is our product.** TernaryCore (Shepherd Scientific, Arty
  A7-100T, CERN-OHL-S v2 + CLA) is a separate joint project of the owner's, not
  a competitor and not TRI CLAW's platform. Keep its RTL out of TRI CLAW
  (Apache-2.0) unless the owner decides the licence question.

## 3. Live state (10:40 UTC)

RunPod balance **$108.18**, spending $2.47/h. All pods: EU-RO-1, Secure Cloud,
network volume `igla-coder-data` (`h6zg0ak7b6`, 80 GB) at `/workspace`.

| Pod | Id | State | What | Ends |
|---|---|---|---|---|
| pair_fp | 9jyh2iirv202b7 | running | fp100m on 10B tokens (step 5) | ~21:15 UTC, self-stops |
| pair_tern | k2ofk1z1w4dbtg | running | ternary 100m on 10B tokens (step 5) | ~22:25 UTC, self-stops |
| data8k | hrodtqx1f8zcvz | running (CPU, $0.96/h) | 8K-token corpus for TRI CLAW, `/workspace/data8k` | ~11:00 UTC, self-stops |
| tcgpu | (not created yet) | — | a launcher on the MacBook creates it when data8k is done, trains `tern_tc` | ~12:00 UTC |

- The **tcgpu launcher** is a background script on the MacBook
  (`handoff/scripts/launch_tc.sh`). If that machine or session stops, it does
  not run. Check: a pod named `tcgpu` exists and `/workspace/runs/tern_tc`
  has a log. If not, run the three commands inside the script by hand.
- Pods stop themselves: `runq.py --stop` waits for `<logs>/PULLED` (created
  after pulling results) up to `--grace_min`, then calls GraphQL `podStop`.
- Everything a pod produced stays on the volume: `runs/`, `logs/`, `data/`,
  `data8k/`, `ft_t27/`.

## 4. Results

**Ladder** (step 3-4, `README.md`, `results/report_2026-09-24.md`). The
metric is validation bits/byte, mix-weighted, at about 20 tokens per
parameter:

| Size | fp | Ternary | Gap | Ternary = fp of |
|---|---|---|---|---|
| 13m | 0.7742 | 0.8901 | +15.0% | - |
| 25m | 0.6594 | 0.7460 | +13.1% | 0.59x |
| 52m | 0.5482 | 0.6093 | +11.2% | 0.66x |
| 100m | 0.4833 | 0.5248 | +8.6% | 0.65x |

Seed spread at 52m: fp 0.4%, ternary 1.7%.

**Multiplier-free** (`research/MULTIPLIER_FREE.md`, 25m ternary, one seed
each):

- ternary weight gradient: +3.6% (context 2048, 0.5B tokens);
- 8-bit LNS attention: +2.3% with base phi, +2.6% with base 2 (context 512,
  0.25B tokens, baseline 0.9687);
- both together: +5.8%.

The LNS costs sit near the ternary seed noise, and phi is not shown to be
special.

**t27 fill-in-the-body** (`research/T27_BENCH.md`). The benchmark is 466 items
from 130 specs at t27 `ef7781b5`. The strict set is 391 items where both
constant mutants fail. Everything is judged by `t27c test-report`.

- zero-shot 52m: 0.5% pass@10;
- after a 3-epoch t27 fine-tune:
  - 52m: fp 1.3% (5 items), ternary 0.3%;
  - 100m: fp 2.0% (8 items), ternary 1.3% (5 items);
- compile@1 stays at 12-14% at every size, and compile failures are the
  bottleneck.

IGLA does not write t27 specs usefully yet.

**Inventory of earlier IGLA-CODER work** (`research/T27_BENCH.md` top): the
work stopped in June at ≤493K parameters on CPU, and no trained coder weights
exist. The queen/bee swarm fills empty bodies with hosted models (GLM-5.x via
the Z.ai Coding Plan, now Nemotron-3). Its merge gate is structural only, with
tests run nightly. Spend on those models is not recorded in dollars anywhere.

## 5. Withdrawn or corrected claims (keep them withdrawn)

- "TNF8 trains without scaling where FP8 diverges": false by construction.
  At equal bits TNF8 Et=2 ⊂ E4M3 and Et=3 ⊂ E5M2, checked exactly.
- "GF16 already runs in the TRI-NET radio path": false. `gf16.rs` is a host
  model, and the modem computes in f32.
- The first LNS speed reading (35K tok/s) was wrong: a stray T=2048 run shared
  the GPU for 1.3 h. Alone it runs at 84K.
- "phi base is better than base 2": not supported (0.3 points, inside noise).
- t27 "pass" means "passes the spec's own tests". Some tests are weak, so the
  strict set is the headline.

## 6. Documents (all in this repo)

- `research/FPGA_STRATEGY.md`: inference/training on FPGA, DDR3 plan, agent
  network, competitors, TRI CLAW roadmap and kill criteria.
- `research/agent_network_calc.py`: capacity and throughput arithmetic
  (AX7203 BRAM holds 8.41M ternary weights; the 32K head dominates DDR
  traffic).
- `research/MULTIPLIER_FREE.md`, `research/EIGHT_BIT_NOTE.md`,
  `research/T27_BENCH.md`, `research/CPU_TRAINING_STUDY.md`.
- `research/site/MAIN_PAGE_PROPOSAL.md` and
  `research/site/blog_small_agents_exact_judge.json`: EN+RU drafts in the
  site's post format. Publishing path: trinity PR → merge → `regen-blog.py` →
  SPA rebuild → `check-deploy-loses-nothing.py` → apex commit. Only with the
  owner's yes.
- `research/sources/`: the research agents' reports with URLs (FPGA
  inference/training reviews, hardware facts, 9 market reports, the IGLA/t27
  inventory).
- `t27_bench.py`: items / check / fim / gen / report.

## 7. The board (TRI CLAW, AX7203)

- The owner's other computer sees:
  - `CP2102N USB to UART Bridge Controller@00130000` → `/dev/cu.usbserial-130`;
  - `Digilent USB Device@00140000` (the AL321 JTAG, FT232H, serial
    `210512180081`).
- **Next command** (IDCODE, read-only, no config file needed); expect
  `0x13636093` for XC7A200T:

  ```bash
  sudo -n /opt/homebrew/bin/openocd -c 'adapter driver ftdi' \
    -c 'ftdi device_desc "Digilent USB Device"' -c 'ftdi vid_pid 0x0403 0x6014' \
    -c 'ftdi channel 0' -c 'ftdi layout_init 0x00e8 0x60eb' -c 'reset_config none' \
    -c 'transport select jtag' -c 'adapter speed 100' \
    -c 'jtag newtap xc7 tap -irlen 6 -ignore-version -expected-id 0x13636093' \
    -c init -c scan_chain -c shutdown
  ```
- **Hazards** (trinity-fpga `docs/TRI_NET_HANDOFF.md`, memory notes):
  - Only one openocd at a time; stacked calls wedge the FTDI cable, and then
    only a physical replug fixes it.
  - Flash at 100 kHz takes about 778 s. Run it in the background.
  - A root openocd cannot be killed without a password.
  - Bitstreams live in SRAM and are lost at power-off.
  - The UART conformance rate is 160000 baud (fleet notes: per-board rates
    near 1.14 Mbaud for trinet nodes).
- **Plan for TRI CLAW on AX7203** (strategy §7):
  1. IDCODE read.
  2. Rerun a known ternary engine's conformance (e.g. `trinet_mac32` or a GF-T
     engine from tri-net; recipes in memory/`fpga_fleet_physical_link.md`).
  3. The first IGLA milestone on silicon: the integer ternary matvec of one
     real `tern_tc` layer computed on the board, bit-equal to the CPU reference.
- **The tc model** (`model.py` size `tc`):
  - shape: 6 layers, d=320, 5 heads with 1 KV head, d_ff 864;
  - 6.46M ternary block weights = 77% of XC7A200T BRAM;
  - 8K vocabulary, so the head has 2.6M parameters;
  - the KV cache goes to DDR3.

## 8. Next steps, in order

1. ~11:00: data8k done → tcgpu trains `tern_tc` (2.0B tokens, ~40 min). Pull
   `runs/tern_tc/summary.json`, record bits/byte (note: 8K-token bits/byte is
   comparable across vocabularies because the metric is per byte).
2. Build t27 FIM data with the 8K tokenizer
   (`t27_bench.py fim --tokenizer /workspace/data8k/tokenizer.json`), fine-tune
   tc on t27, benchmark it.
3. Board: IDCODE, then conformance of an existing ternary engine, then one
   real tc layer on silicon, bit-exact against the CPU.
4. ~21:15 / ~22:25: pairs done → step 6: `queues.py gen --models
   fp100m_pair,tern100m_pair` on a GPU pod, then `queues.py exec` on a CPU pod
   (MultiPL-E pinned at `3025a531…`), then `eval.py score`. Then the gate
   decision (extend to 20B tokens needs more data).
5. t27 on the pair checkpoints (`queues.py t27 --models
   fp100m_pair,tern100m_pair`), then the levers in `research/T27_BENCH.md`.
6. Integer-only reference inference (C) for tc: the golden model the board
   must match. Measure its quality against the float model first.
7. Second seeds for the LNS arms before any paper (stop rules in
   `MULTIPLIER_FREE.md`).

## 9. Operating notes

- **git:** `/usr/bin/git` fails on the unaccepted Xcode licence. Use
  `/Library/Developer/CommandLineTools/usr/bin/git`. Push with the gHashTag
  token for one command only, without switching the active gh account:
  `GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=http.https://github.com/.extraheader
  GIT_CONFIG_VALUE_0="AUTHORIZATION: basic $(printf 'x-access-token:%s'
  "$(gh auth token --user gHashTag)" | base64)" git push`.
  - Commit messages: English, no Cyrillic, with the Co-Authored-By trailer.
  - No force-push.
- **RunPod:**
  - `rp.py` is a stdlib client. REST is `https://rest.runpod.io/v1` and
    GraphQL is `https://api.runpod.io/graphql`. Cloudflare blocks the
    Python-urllib user agent, so use a custom UA.
  - The pod-scoped key is refused by REST (403) but accepted by GraphQL.
  - `pod.py` subcommands: up, push, ssh, launch, pull, upload, status, wait,
    stop. Pod state lives in `work/pods/<name>.json`.
  - The SSH key is `~/.ssh/igla_runpod_ed25519`, and it exists only on the
    MacBook. On another machine, create a new key for new pods. Old pods keep
    running and self-stop; their results are on the volume.
  - `upload` uses `rsync -rlt`, because the volume refuses chown.
- **Stopping a queue:** `kill $(pgrep -f '[t]rain\.py')` on the pod, then
  check that `nvidia-smi` shows 0%. `pkill -f` sent over ssh kills its own
  shell, and killing runq does not stop its train.py.
- **t27c:** built from t27 `ef7781b5` with zig 0.16.0 (`/Users/ssdm4/local/zig`
  on the MacBook). Rebuild with `cargo build --release` in the t27 checkout.
  `test-report` builds under `$TMPDIR/t27c-test-report-<spec>`, so give each
  parallel worker its own TMPDIR (t27_bench does).
- **Budget rules:** log every step's balance before and after in `LEDGER.md`.
  Purchases or top-ups only with the owner's explicit yes on amount, account
  and saved payment method. Stop pods, never terminate the owner's pods, and
  keep the volume.
- **Publishing rules:** nothing goes to t27.ai without the owner's yes. The TNF
  format paper stays closed until TNF beats MXFP4 on the block axis (owner's
  stop rule).

## 10. The archive

`handoff/igla_context_2026-09-24.tar.gz` holds what git ignores or what lived
outside the repo. Unpack it at the repo root:

- `results/runs/`: summaries and logs of every run (no checkpoints; those are
  on the volume).
- `work/pods/*.json`, `work/volume.json`: pod ids and creation bodies (no env,
  no keys).
- `t27/items.jsonl` (+ `.log`, controls): the benchmark items at `ef7781b5`.
- `t27/results/`: candidates and judgements for every model run.
- `scripts/`: the launchers (tc, t27 100m), `gh_commit.py`.
- `memory/`: the session's memory notes.
- `sources/`: the same research reports as `research/sources/`.

Large items left out because they can be rebuilt:

- `ft_t27` (46 MB): `t27_bench.py fim` with the pool list and t27 `ef7781b5`.
- The t27 source copy: clone t27 at `ef7781b5`.
- The t27c binary: build it.
- Model checkpoints: they are on the volume.
