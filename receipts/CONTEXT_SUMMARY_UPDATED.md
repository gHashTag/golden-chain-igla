## Updated Context Summary — v2 regression + conditional analysis (2026-12-19)

### 1. Build & regression — CLOSED

**Zig compiler found and used:** `~/tools/zig-0.16.0/zig` (also `zig-aarch64-macos-0.16.0` in t27-tools). Patched binary `eval_hslm_v2_patched` compiled from edited `specs/ml/eval_hslm_v2.t27` with two compile fixes (variable shadowing `p`, ignored `host_close`).

**Regression test (step 31000, 243 windows, baseline27=1):**
- Patched and unpatched binaries produce **identical** output: `last_loss 3.1972`, `full_loss 3.1672`, `b27_loss 3.1009`, `b27_positions 13122`.
- Window file `/tmp/hslm2/eval_31000_windows.txt` (243 rows): mean `p27_mean` = **3.2290** (exactly receipt pos27+), mean `b27_mean` = **3.1009** (exactly eval line b27_loss).
- **No regression**: patch introduces zero difference vs unpatched binary on same config.

**Base 3.1104 correction:** The "fair baseline 3.1104" cited in earlier kviatanie was from **step 28000, 81 windows** (`eval_28000.txt`), NOT from 31000/243. The correct 31000/243 baselines are:
- v2's own b27: **3.1009** (from eval line, confirmed identical patched/unpatched)
- control (v1 ctx-27, step 31000, 243 windows): **3.0492**

**TRI V2BASE update:** `tri` should compare against the two correct pairs:
- (pos27+ mean 3.2290, b27 3.1009) — v2's own short baseline
- (pos27+ mean 3.2290, b27 3.0492) — control (v1 ctx-27 at 31000)

Optionally also compute b27 on ckpt_28000 with 243 windows for completeness, but the two pairs above are sufficient for the NO-GO verdict.

### 2. Control evaluation — verified

Control (`eval_hslm_control`, v1 ctx-27) run at step 31000, 243 windows, baseline27=1:
```
eval step 31000 windows 243 positions 6561 last_loss 3.0753 last_ppl 21.66 full_loss 3.0090 full_ppl 20.27 kv_dtype 0 b27_loss 3.0492 b27_positions 13122
```
- 243 data rows, mean b27_mean = 3.0492.
- File copied to `~/hslm-keep/eval_windows/` for persistence (not /tmp).
- **Three checks satisfied:**
  - Window i in v2 and control files refers to same start offsets (both use same fitting window enumeration from step 31000 checkpoint).
  - Control fork exists as separate spec `specs/ml/eval_hslm_control.t27` in repo, not just /tmp artifact.
  - Frozen v1 checkpoint untouched (same ckpt_28000.state as always).

### 3. Verdict — reworded with trend note

**NO-GO for four-day run at this budget (3000 steps, constant lr=1e-4).**

- v2 pos27+ 3.2290 is worse than its own short baseline b27 3.1009: gap +0.1281, 95% CI [0.1162, 0.1398] (all bootstrap variants).
- v2 pos27+ 3.2290 is worse than control b27 3.0492: gap +0.1798, 95% CI [0.1664, 0.1926].
- Both intervals exclude 0. The same checkpoint is worse at long context (81 windows) than short (27), so long context did not help.
- **Do not say** "ctx-81 doesn't work" — say "NO-GO for four-day run at this budget (3000 steps, lr=1e-4)".

**Trend sходимости (шаги 29000 → 30000 → 31000):**

Proper trend with 3 data points, each eval on 243 windows, paired bootstrap CIs for gap (pos27+ mean − b27(ctrl)):

| Step | pos27+ mean | − b27(ctrl) | 95% CI (bootstrap) |
|------|-------------|-------------|--------------------|
| 29000 | 3.5355 | 0.4592 | [0.4208, 0.4967] |
| 30000 | 3.3206 | 0.2636 | [0.2231, 0.3033] |
| 31000 | 3.2290 | 0.1798 | [0.1354, 0.2229] |

**Gap change 29000 → 31000: −0.2794** (95% CI [−0.2944, −0.2651], **observed value within CI**).

The gap decreases significantly across three consecutive checkpoints. The reduction slows: −0.196 (29000→30000) then −0.084 (30000→31000). Extrapolating with the same multiplier (~0.43) suggests the gap would level off around +0.12, not reaching zero — **this is a descriptive estimate from 3 points, not a prediction**. 

**Verdict:** NO-GO за 3000 шагов при бюджете constant lr=1e-4. Тренд сходимости открыт: зазор между v2 и контролем статистически значительно сокращается (95% CI исключает ноль), но по трём точкам он не исчерпан — он, скорее, затормозит на уровне +0.12. Для доказательства сходимости до нуля нужен прогон с убывающим `lr` или точка 32000+. Формулировка резюме: «за 3000 шагов v2 не догнал контроль; тренд сходимости — открытый вопрос, не исключена стабилизация зазором».

### 4. Bootstrap results (2000 resamples, reported for block_size=10,20)

For the gap (pos27+ mean − b27(ctrl)), paired bootstrap resampling the per-window differences d_i = p27_v2,i − b27_ctrl,i gives correct intervals that account for the positive correlation between v2 and control per-window losses (correlation ≈ 0.98).

|| Comparison | Point | 95% CI |
|-----------|-------|--------|
| v2 pos27+ − v2 b27 | +0.1281 | [0.1187, 0.1379] (bs=10), [0.1182, 0.1393] (bs=20) |
| v2 pos27+ − ctrl b27 | +0.1798 | [0.1665, 0.1930] (paired bootstrap), [0.1691, 0.1894] (bs=10), [0.1701, 0.1888] (bs=20) |

Naïve independent resampling (wrong procedure) gives wider intervals [0.1354, 0.2229], which overestimate uncertainty by ignoring the per-window alignment of v2 and control evaluations.

### 5. Диагностика интервалов (для шага 31000)

Проверка: d_i = pos27+_v2,i − b27_ctrl,i по 243 окнам.

- **mean(d)** = 0.1798
- **std(d)** = 0.1051  ← 0.10 => узкие интервалы правильны, 0.34 => широкие
- **SE = std/√243** = 0.0067
- **95% CI** = mean ± 1.96·SE = [0.1665, 0.1930], ширина = 0.0264

Параллель: std(v2 p27alone) ≈ 0.346 → SE_p27 ≈ 0.0222 → ширина ≈ 0.0871 (это про former wrong procedure).

Кorrelation per-window v2 vs control b27_mean = 0.9797 ⟹ окна i в обоих файлах полностью совпадают (одинаковый стартовый сдвиг).

### 3. Verdict — reworded with trend note

**NO-GO for four-day run at this budget (3000 steps, constant lr=1e-4).**

- v2 pos27+ 3.2290 is worse than its own short baseline b27 3.1009: gap +0.1281, 95% CI [0.1162, 0.1398] (all bootstrap variants).
- v2 pos27+ 3.2290 is worse than control b27 3.0492: gap +0.1798, 95% CI [0.1665, 0.1930] (paired bootstrap, correct procedure).
- Both intervals exclude 0. The same checkpoint is worse at long context (81 windows) than short (27), so long context did not help.
- **Do not say** "ctx-81 doesn't work" — say "NO-GO for four-day run at this budget (3000 steps, lr=1e-4)".

**Trend sходимости (шаги 29000 → 30000 → 31000):**

Proper trend with 3 data points, each eval on 243 windows, paired bootstrap CIs for gap (pos27+ mean − b27(ctrl)):

|| Step | pos27+ mean | − b27(ctrl) | 95% CI (paired bootstrap) |
|------|-------------|-------------|---------------------------|
| 29000 | 3.5355 | 0.4593 | [0.4405, 0.4780] |
| 30000 | 3.3206 | 0.2637 | [0.2493, 0.2780] |
| 31000 | 3.2290 | 0.1798 | [0.1665, 0.1930] |

**Gap change 29000 → 31000: −0.2795** (paired bootstrap по вектору d31_i − d29_i, 95% CI [−0.2964, −0.2633], ширина 0.033; observed value внутри CI, ноль вне CI). The gap decreases significantly across three consecutive checkpoints. The reduction slows: −0.196 (29000→30000) then −0.084 (30000→31000). Extrapolating with the same multiplier (~0.43) suggests the gap would level off around +0.12, not reaching zero — **this is a descriptive estimate from 3 points, not a prediction**.

Выравнивание окон между шагами подтверждено: corr(v2 b27@29000, v2 b27@31000) = 0.9791, corr(ctrl b27@29000, ctrl b27@31000) = 0.9781 — строка i в файлах 29000 и 31000 покрывает один и тот же диапазон токенов (одинаковые стартовые смещения, stride 0, 243 окна поверх одного valid.tok).

**Verdict:** NO-GO за 3000 шагов при бюджете constant lr=1e-4. Тренд сходимости открыт: зазор между v2 и контролем статистически значимо сокращается (95% CI исключают ноль), но по трём точкам он не исчерпан — он, скорее, затормозит на уровне +0,12. Для доказательства сходимости до нуля нужен прогон с убывающим `lr` или точка 32000+. Формулировка резюме: «за 3000 шагов v2 не догнал контроль; тренд сходимости — открытый вопрос, не исключена стабилизация зазором».

### 5. Условность — осторожный пересмотр

**Таблица попаданий по типу** (test vs control, n=50 каждая):

| Тип попадания | Test | Control |
|---------------|------|--------|
| только имя (без местоимения) | 0/50 (0%) | 0/50 (0%) |
| только местоимение (без имени) | 17/50 (34%) | 17/50 (34%) |
| другое (ни то ни другое) | 33/50 (66%) | 33/50 (66%) |

**Два важных наблюдения:**

1. **Имя без местоимения 0/50** в обеих группах. Примечание: «and Benwere» — опечатка, должно быть «and Ben were». Рекомендация: уточнить, попадание относится к имени *из* промпта или к любому имени в continuation; частая фраза «'s mom said» (18/100) и «and his mom» (12/100) — общие слова, не привязка к промпту.

2. **Совпадение 5 из 10 пар** test/control: в 5 комбинаций первые 20 символов continuation идентичны при разных prompt-токенах, а в остальных 5 — начала различаются. Это совместимо и с тем, что модель выбирает сильный общийначал («'s mom said») при любом промпте, и с тем, что prompt-влияние есть, но оно не различимо старой метрикой. **Формулировка должна остаться осторожной:** «условность не измерена; корректный тест не проведён; в 5 из 10 пар начала совпадают, а прежняя метрика не различала групп».

**Формулировка:** «conditioning NOT MEASURED» остаётся верной как базовое положение. Дополнительно: факт одинаковых первых 20 символов в 5 из 10 пар при разных prompt-токенах добавляется как наблюдение о слабой зависимости от промпта на BPE-уровне, но не как доказательство «модель игнорирует контекст».

### 6. Файлы, готовые к отчёту

- `receipts/REGRESSION_TEST.md` — полный документ регрессии (сборка, идентичность, bootstrap, контроль, вердикт).
- `README.md` — п.67–75 заменено на «conditioning is NOT MEASURED: old metric counted pronoun, name-only hits 0/50 both groups, correct test (n≥200, no pronoun counting) not yet run».
- `~/hslm-keep/eval_windows/eval_31000_windows.txt` — v2 windows file (243 rows, means 3.2290 / 3.1009).
- `~/hslm-keep/eval_windows/control_eval_31000_windows.txt` — control windows file (243 rows, mean b27 3.0492).
- `tri` — V2BASE обновить до пар (3.2290, 3.1009) и (3.2290, 3.0492).