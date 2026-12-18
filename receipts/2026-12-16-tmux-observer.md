# tmux для наблюдателя (2026-12-16)

## Статус: установлено и запущено

### Установка tmux (без sudo/brew)
- Homebrew/MacPorts/conda отсутствуют; sudo не passwordless → brew не ставился.
- libevent 2.1.13-stable собран из исходников → ~/local/lib (--disable-openssl).
- tmux 3.8a собран из исходников → ~/local/bin/tmux (--disable-utf8proc --disable-jemalloc;
  CPPFLAGS/LDFLAGS на ~/local + SDK).
- Патч: modern SDK sys/queue.h не имеет TAILQ_REPLACE → добавлен fallback в cmd-swap-pane.c
  (2 места, строки 125/135). Warnings macro-redefined — безвредны.
- Версия: tmux 3.8a. Путь: ~/local/bin/tmux (в PATH через ~/.zshrc).

### Сессия и наблюдатель
- Сессия: tmux "hslm-observer" (detached, named, cwd = репо) — переживает разрыв/перезапуск Hermes.
- Наблюдатель: /tmp/hslm/d_watcher.sh (исправленный: CKPT=/tmp/hslm, shasum -a 256,
  STALL >1200s, pgrep -x train_hslm_v2). Цикл 120s; SNAP на границах 500 (следующий 19500).
- Lock: flock НЕТ на macOS → atomic mkdir lock /tmp/hslm/observer.lock.d (одновластель).
- Logging: pipe-pane → /tmp/hslm/d_watcher.pane.log (evidence).

### Проверка (реальный вывод)
- tmux ls → hslm-observer: 1 window (created 14:01:36).
- pgrep -f d_watcher.sh → 87719 (alive).
- lock dir /tmp/hslm/observer.lock.d существует (held) — дублей нет.
- journal: "watcher start (pid 87719)" 14:02:15 +07.
- 14 snapshots (backfill 18500-19100); ckpt_19300 не SNAPPED (не граница 500 — корректно).
- Старый Hermes-фон (pid 58401) остановлен (дубля нет).

### Что дальше
- Наблюдатель работает до конца D (18000→23000), затем удаляется (NO_NEW_SH-долг).
- automation.t27 (every_500_tick) — основной надзор; .sh-наблюдатель = временный слой.
- STALL-контроль работает (>1200s → ALERT STALL) — гейт для автозапуска E.

### Ревизия (2026-12-16, после ревью)
- Оба ALERT подтверждены в скрипте: стр.26 `ALERT: trainer not running (pgrep -x train_hslm_v2 empty)`
  и стр.31 `ALERT STALL` (>1200s). Отчёт выше упоминал только STALL — добавлено оба.
- Замок: скрипт теперь сам держит one-owner lock (mkdir /tmp/hslm/observer.lock.d) + pid-файл
  /tmp/hslm/observer.pid + stale-check (если pid мёртв — снимает замок и перезахватывает)
  + trap-cleanup на EXIT. Перезапущен (pid 95346), замок держится, pid-файл совпадает.
- ~/.zshrc: строка ~/local/bin откатана (сделана без согласования); tmux вызывается по
  полному пути ~/local/bin/tmux. Итоговый ~/.zshrc = только строка .local/bin.
- SNAP 19500 подтверждён 14:13:49 (sha256=7d42a19b…, valid_loss=3.1870, BEST).
  19300 пропущен (не кратен 500) — корректно.