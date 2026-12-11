# gor-timer

Pomodoro, minutnik i stoper w terminalu — jeden plik bash, zero zależności.
Pomodoro, countdown and stopwatch for the terminal — one bash file, no dependencies.

![gor-timer](docs/screenshot.png)

**[Polski](#polski)** · **[English](#english)**

---

## Polski

### Co to jest

`gor-timer.sh` to trzy narzędzia w jednym:

- **pomodoro** — 25 min pracy, 5 min przerwy, po 4 cyklach długa przerwa (15 min)
- **minutnik** — dowolny czas, np. `10m`, `90s`, `1h30m`
- **stoper** — z międzyczasami

Wielkie cyfry rysowane blokami `█`, pasek postępu, informacja o godzinie
zakończenia, dzisiejsze statystyki i powiadomienia systemowe. Wszystko działa
w terminalu, bez `sudo` i bez plików konfiguracyjnych.

### Funkcje

- **Pomodoro** — automatyczne przejścia praca → przerwa → praca, długa przerwa po `N` cyklach
- **Minutnik** — `10m`, `90s`, `1h30m`, `45` (same cyfry = minuty)
- **Stoper** — start/pauza, reset, międzyczasy (`l`)
- **Wielkie cyfry** — stylizowany font ANSI Shadow (6 linii), z fallbackiem na zwykły zapis przy bardzo wąskim terminalu
- **Pasek postępu** i procent, kolor zależny od trybu
- **Godzina zakończenia** — „koniec o 17:45”
- **Statystyki** — dzisiejszy i tygodniowy czas skupienia, 7-dniowy wykres, ostatnie sesje
- **Powiadomienia** — `notify-send` po zakończeniu fazy
- **Dźwięk** — `canberra-gtk-play` / `pw-play` / `aplay`, z fallbackiem na bell terminala
- **Klawisze** — pauza, pominięcie fazy, reset, międzyczas, wyjście
- **Bezpieczny dla terminala** — alternatywny ekran, ukryty kursor, przywracanie stanu
- **Responsywny** — od 40×14 do dużych terminali

### Wymagania

- Linux z bash ≥ 5
- `coreutils` (zawsze jest)
- Opcjonalnie:
  - `libnotify-bin` — powiadomienia (`notify-send`)
  - `libcanberra-gtk3-module` / `pipewire` / `alsa-utils` — dźwięk
  - `xdg-utils` — nie jest wymagane

Brak powiadomień lub dźwięku niczego nie psuje — timer działa dalej.

### Instalacja

```bash
git clone https://github.com/multicolor-rgb/gor-timer.git
cd gor-timer
chmod +x gor-timer.sh
./gor-timer.sh
```

Możesz też po prostu skopiować `gor-timer.sh` w dowolne miejsce.

### Użycie

```bash
./gor-timer.sh                    # pomodoro 25/5/15, 4 cykle
./gor-timer.sh 10m                # minutnik na 10 minut
./gor-timer.sh 90s                # minutnik na 90 sekund
./gor-timer.sh 1h30m              # minutnik na 1,5 godziny
./gor-timer.sh 45                 # 45 minut (same cyfry = minuty)
./gor-timer.sh --stopwatch        # stoper
./gor-timer.sh --stats            # statystyki i wyjście
./gor-timer.sh --once             # jedna klatka (podgląd/screenshot)
```

| Opcja | Opis |
|---|---|
| `--work CZAS` | długość pracy w pomodoro (domyślnie `25m`) |
| `--break CZAS` | krótka przerwa (domyślnie `5m`) |
| `--long CZAS` | długa przerwa (domyślnie `15m`) |
| `--cycles N` | liczba cykli do długiej przerwy (domyślnie `4`) |
| `-w, --stopwatch` | tryb stopera |
| `--stats` | pokaż statystyki i wyjdź |
| `--once` | wypisz jedną klatkę i wyjdź |
| `--no-color` | bez kolorów ANSI |
| `--no-notify` | bez powiadomień systemowych |
| `--no-sound` | bez dźwięku |
| `-h, --help` | pomoc |

| Klawisz | Akcja |
|---|---|
| `space` | start / pauza |
| `s` | pomiń fazę (pomodoro) lub zakończ minutnik |
| `r` | reset bieżącej fazy |
| `l` | międzyczas (stoper) |
| `q` | wyjście |

### Przykłady

```bash
# własne proporcje pomodoro
./gor-timer.sh --work 50m --break 10m --long 25m --cycles 3

# szybki test faz (2 s pracy, 1 s przerwy)
./gor-timer.sh --work 2s --break 1s --long 2s --cycles 2

# cisza: bez powiadomień i dźwięku
./gor-timer.sh 15m --no-notify --no-sound
```

### Statystyki

Każda ukończona sesja **pracy** (pomodoro) i **minutnika** jest zapisywana w:

```
${XDG_DATA_HOME:-~/.local/share}/gor-timer/sessions.tsv
```

Format: `epoch<TAB>tryb<TAB>sekundy`. Przerwy i pominięte fazy nie są liczone.

`./gor-timer.sh --stats` pokazuje:

- dzisiejszy czas skupienia i liczbę sesji
- sumę od początku
- wykres ostatnich 7 dni
- 5 ostatnich sesji z godziną

### Dostosowanie

- **Domyślne czasy** — stałe `WORK_SEC`, `BREAK_SEC`, `LONG_SEC`, `CYCLES` na górze pliku
- **Kolory** — funkcja `palette()`
- **Font zegara** — funkcja `glyph()` (bitmapy ANSI Shadow); podgląd rozmiaru przez `GOR_TIMER_COLS` / `GOR_TIMER_LINES`:

```bash
GOR_TIMER_COLS=120 GOR_TIMER_LINES=40 ./gor-timer.sh --once
```

- **Powiadomienia i dźwięk** — funkcje `notify_end()` i `play_end()`

### Rozwiązywanie problemów

| Problem | Rozwiązanie |
|---|---|
| Brak powiadomień | `sudo apt install libnotify-bin`; sprawdź `notify-send test` |
| Brak dźwięku | doinstaluj `libcanberra-gtk3-module` lub `alsa-utils`; timer i tak użyje bela |
| „Tryb live wymaga TTY” | uruchamiaj w terminalu, nie w pipe; do podglądu użyj `--once` |
| Cyfry się nie mieszczą | powiększ terminal; minimum to 40×14, wygodnie 80×24 |
| Statystyki puste | sesje liczą się po **ukończeniu** fazy; pominięte nie są zapisywane |
| Zły format czasu | dozwolone: `45`, `90s`, `10m`, `1h30m` |

### Jak to działa

- Czas mierzony jest z `EPOCHREALTIME` (bez dryfowania), a nie ze zwykłego `sleep`
- Rysowanie w alternatywnym ekranie, odświeżanie tylko gdy zmienia się sekunda
- Fazy pomodoro przełączają się automatycznie; `space` pauzuje
- Statystyki to prosty plik TSV — łatwy do backupu i analizy

### Rozwój

```bash
bash -n gor-timer.sh
GOR_TIMER_COLS=80  GOR_TIMER_LINES=24 ./gor-timer.sh --once --no-color
GOR_TIMER_COLS=120 GOR_TIMER_LINES=40 ./gor-timer.sh --once --no-color
```

---

## English

### What it is

`gor-timer.sh` packs three tools into one script:

- **pomodoro** — 25 min work, 5 min break, a long 15 min break after 4 cycles
- **countdown** — any duration, e.g. `10m`, `90s`, `1h30m`
- **stopwatch** — with lap times

Big block digits (`█`), a progress bar, finish time, today's focus stats and
desktop notifications. Runs entirely in the terminal, no `sudo`, no config files.

### Features

- **Pomodoro** — automatic work → break → work transitions, long break after `N` cycles
- **Countdown** — `10m`, `90s`, `1h30m`, `45` (bare numbers = minutes)
- **Stopwatch** — start/pause, reset, laps (`l`)
- **Big digits** — stylized ANSI Shadow font (6 lines), falling back to plain text on very narrow terminals
- **Progress bar** and percentage, colored per mode
- **Finish time** — “ends at 17:45”
- **Stats** — today and all-time focus time, 7-day chart, recent sessions
- **Notifications** — `notify-send` when a phase ends
- **Sound** — `canberra-gtk-play` / `pw-play` / `aplay`, falling back to the terminal bell
- **Keys** — pause, skip phase, reset, lap, quit
- **Terminal-safe** — alternate screen, hidden cursor, state restored on exit
- **Responsive** — from 40×14 up to large terminals

### Requirements

- Linux with bash ≥ 5
- `coreutils` (always present)
- Optional:
  - `libnotify-bin` — notifications (`notify-send`)
  - `libcanberra-gtk3-module` / `pipewire` / `alsa-utils` — sound

Missing notifications or sound never breaks the timer.

### Install

```bash
git clone https://github.com/multicolor-rgb/gor-timer.git
cd gor-timer
chmod +x gor-timer.sh
./gor-timer.sh
```

You can also just copy `gor-timer.sh` anywhere and run it.

### Usage

```bash
./gor-timer.sh                    # pomodoro 25/5/15, 4 cycles
./gor-timer.sh 10m                # 10 minute countdown
./gor-timer.sh 90s                # 90 second countdown
./gor-timer.sh 1h30m              # 1.5 hour countdown
./gor-timer.sh 45                 # 45 minutes (bare numbers = minutes)
./gor-timer.sh --stopwatch        # stopwatch
./gor-timer.sh --stats            # print stats and exit
./gor-timer.sh --once             # one frame (preview/screenshot)
```

| Option | Description |
|---|---|
| `--work TIME` | pomodoro work length (default `25m`) |
| `--break TIME` | short break (default `5m`) |
| `--long TIME` | long break (default `15m`) |
| `--cycles N` | cycles before a long break (default `4`) |
| `-w, --stopwatch` | stopwatch mode |
| `--stats` | print statistics and exit |
| `--once` | print a single frame and exit |
| `--no-color` | disable ANSI colors |
| `--no-notify` | disable desktop notifications |
| `--no-sound` | disable sound |
| `-h, --help` | help |

| Key | Action |
|---|---|
| `space` | start / pause |
| `s` | skip phase (pomodoro) or finish countdown |
| `r` | reset current phase |
| `l` | lap (stopwatch) |
| `q` | quit |

### Examples

```bash
# custom pomodoro ratios
./gor-timer.sh --work 50m --break 10m --long 25m --cycles 3

# quick phase test (2 s work, 1 s break)
./gor-timer.sh --work 2s --break 1s --long 2s --cycles 2

# silent mode
./gor-timer.sh 15m --no-notify --no-sound
```

### Statistics

Every completed **work** (pomodoro) and **countdown** session is stored in:

```
${XDG_DATA_HOME:-~/.local/share}/gor-timer/sessions.tsv
```

Format: `epoch<TAB>mode<TAB>seconds`. Breaks and skipped phases are not counted.

`./gor-timer.sh --stats` shows:

- today's focus time and session count
- all-time total
- a 7-day chart
- the last 5 sessions with timestamps

### Customization

- **Defaults** — `WORK_SEC`, `BREAK_SEC`, `LONG_SEC`, `CYCLES` at the top of the file
- **Colors** — `palette()`
- **Clock font** — `glyph()` (ANSI Shadow bitmaps); preview sizes with `GOR_TIMER_COLS` / `GOR_TIMER_LINES`:

```bash
GOR_TIMER_COLS=120 GOR_TIMER_LINES=40 ./gor-timer.sh --once
```

- **Notifications and sound** — `notify_end()` and `play_end()`

### Troubleshooting

| Problem | Fix |
|---|---|
| No notifications | `sudo apt install libnotify-bin`; test with `notify-send test` |
| No sound | install `libcanberra-gtk3-module` or `alsa-utils`; the timer still uses the bell |
| “Live mode requires a TTY” | run it in a terminal, not in a pipe; use `--once` for previews |
| Digits don't fit | enlarge the terminal; minimum is 40×14, 80×24 is comfortable |
| Empty stats | sessions are counted only after a phase **completes**; skipped phases are not stored |
| Bad time format | allowed: `45`, `90s`, `10m`, `1h30m` |

### How it works

- Time is measured with `EPOCHREALTIME` (no drift), not with plain `sleep`
- Runs on the alternate screen and redraws only when the second changes
- Pomodoro phases advance automatically; `space` pauses
- Stats are a plain TSV file — easy to back up or analyze

### Contributing

```bash
bash -n gor-timer.sh
GOR_TIMER_COLS=80  GOR_TIMER_LINES=24 ./gor-timer.sh --once --no-color
GOR_TIMER_COLS=120 GOR_TIMER_LINES=40 ./gor-timer.sh --once --no-color
```
