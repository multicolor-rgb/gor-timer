#!/usr/bin/env bash
#
# gor-timer.sh — pomodoro, minutnik i stoper w terminalu
#
# Tryby:
#   ./gor-timer.sh                 pomodoro 25/5 (długa przerwa 15 co 4 cykle)
#   ./gor-timer.sh 10m             minutnik na 10 minut
#   ./gor-timer.sh 1h30m           minutnik na 1,5 godziny
#   ./gor-timer.sh 45              minutnik na 45 minut
#   ./gor-timer.sh --stopwatch     stoper z międzyczasami
#   ./gor-timer.sh --stats         statystyki skupienia
#
# Klawisze: space start/pauza · s pomiń · r reset · l międzyczas · q wyjście
#
# Bez zależności. Opcjonalnie: notify-send (powiadomienia),
# canberra-gtk-play / pw-play / aplay (dźwięk).
#
set -u
shopt -s extglob

VERSION="1.1"

# ------------------------------------------------------------------ domyślne ---
WORK_SEC=1500        # 25 min
BREAK_SEC=300        # 5 min
LONG_SEC=900         # 15 min
CYCLES=4

MODE="pomodoro"       # pomodoro | countdown | stopwatch
COLOR=1
NOTIFY=1
SOUND=1
ONCE=0
STATS_ONLY=0

# ---------------------------------------------------------------- lokalizacja ---
export LC_NUMERIC=C
case "${LC_ALL:-${LC_CTYPE:-${LANG:-}}}" in
    *UTF-8*|*utf8*|*UTF8*) ;;
    *) unset LC_ALL; export LC_ALL=C.UTF-8 ;;
esac

# -------------------------------------------------------------------- kolory ---
if [[ -t 1 && ${TERM:-dumb} != dumb ]]; then COLOR=1; else COLOR=0; fi

palette() {
    if ((COLOR)); then
        RST=$'\e[0m'; BOLD=$'\e[1m'; DIM=$'\e[2m'
        RED=$'\e[31m'; GRN=$'\e[32m'; YEL=$'\e[33m'
        BLU=$'\e[34m'; MAG=$'\e[35m'; CYN=$'\e[36m'
        WHT=$'\e[97m'; GRY=$'\e[90m'
    else
        RST=''; BOLD=''; DIM=''; RED=''; GRN=''; YEL=''
        BLU=''; MAG=''; CYN=''; WHT=''; GRY=''
    fi
}
palette

# --------------------------------------------------------------------- pomoc ---
usage() {
    cat <<EOF
gor-timer.sh v${VERSION} — pomodoro, minutnik i stoper w terminalu

Użycie:
  ./gor-timer.sh [opcje] [CZAS]
  ./gor-timer.sh --stopwatch
  ./gor-timer.sh --stats

Tryby:
  (bez argumentu)        pomodoro: praca 25m / przerwa 5m / długa 15m
  CZAS                   minutnik, np. 10m, 90s, 1h30m, 45 (same cyfry = minuty)
  -w, --stopwatch        stoper z międzyczasami
      --stats            pokaż statystyki i wyjdź

Opcje:
      --work CZAS        długość pracy w pomodoro (domyślnie 25m)
      --break CZAS       krótka przerwa (domyślnie 5m)
      --long CZAS        długa przerwa (domyślnie 15m)
      --cycles N         liczba cykli do długiej przerwy (domyślnie 4)
      --once             wypisz jedną klatkę i wyjdź (podgląd/screenshot)
      --no-color         bez kolorów
      --no-notify        bez powiadomień systemowych
      --no-sound         bez dźwięku
  -h, --help             ta pomoc

Klawisze:
  space   start / pauza
  s       pomiń fazę (pomodoro) lub zakończ minutnik
  r       reset bieżącej fazy
  l       międzyczas (stoper)
  q       wyjście

Statystyki zapisują się w:
  \${XDG_DATA_HOME:-~/.local/share}/gor-timer/sessions.tsv
EOF
}

now_ms() {
    local t=${EPOCHREALTIME/./}
    NOW_MS=$((10#$t / 1000))
}

# "1h30m" / "90s" / "25" → DUR_SEC
parse_duration() {
    local s=$1 total=0 num unit
    [[ -n $s ]] || return 1
    if [[ $s =~ ^[0-9]+$ ]]; then
        DUR_SEC=$((10#$s * 60))
        ((DUR_SEC > 0)) || return 1
        return 0
    fi
    while [[ -n $s ]]; do
        if [[ $s =~ ^([0-9]+)([hms])(.*)$ ]]; then
            num=$((10#${BASH_REMATCH[1]}))
            unit=${BASH_REMATCH[2]}
            s=${BASH_REMATCH[3]}
            case $unit in
                h) total=$((total + num * 3600)) ;;
                m) total=$((total + num * 60)) ;;
                s) total=$((total + num)) ;;
            esac
        else
            return 1
        fi
    done
    ((total > 0)) || return 1
    DUR_SEC=$total
}

# liczba sesji → "sesja" / "sesje" / "sesji" (→ SES)
sesje_word() {
    local n=$1 d s
    d=$((n % 10)); s=$((n % 100))
    if ((n == 1)); then
        SES="sesja"
    elif ((d >= 2 && d <= 4 && !(s >= 12 && s <= 14))); then
        SES="sesje"
    else
        SES="sesji"
    fi
}

# sekundy → "1h 05m" / "25m" / "45s" (→ FDUR)
fmt_dur() {
    local s=$1 h m
    h=$((s / 3600)); m=$(((s % 3600) / 60))
    if ((h > 0)); then FDUR="${h}h $(printf '%02d' "$m")m"
    elif ((s >= 60)); then FDUR="${m}m"
    else FDUR="${s}s"
    fi
}

# sekundy → "25:00" / "90:00" (minuty mogą przekraczać 59) → TIMESTR
fmt_clock() {
    local s=$1
    ((s < 0)) && s=0
    printf -v TIMESTR '%02d:%02d' $((s / 60)) $((s % 60))
}

# ------------------------------------------------------------------ cyfry ---
# font ANSI Shadow (figlet) — 6 linii, zmienna szerokość
glyph() {
    case $1 in
        0)
            A0=' ██████╗ '; A1='██╔═████╗'; A2='██║██╔██║'; A3='████╔╝██║'; A4='╚██████╔╝'; A5=' ╚═════╝ ' ;;
        1)
            A0=' ██╗'; A1='███║'; A2='╚██║'; A3=' ██║'; A4=' ██║'; A5=' ╚═╝' ;;
        2)
            A0='██████╗ '; A1='╚════██╗'; A2=' █████╔╝'; A3='██╔═══╝ '; A4='███████╗'; A5='╚══════╝' ;;
        3)
            A0='██████╗ '; A1='╚════██╗'; A2=' █████╔╝'; A3=' ╚═══██╗'; A4='██████╔╝'; A5='╚═════╝ ' ;;
        4)
            A0='██╗  ██╗'; A1='██║  ██║'; A2='███████║'; A3='╚════██║'; A4='     ██║'; A5='     ╚═╝' ;;
        5)
            A0='███████╗'; A1='██╔════╝'; A2='███████╗'; A3='╚════██║'; A4='███████║'; A5='╚══════╝' ;;
        6)
            A0=' ██████╗ '; A1='██╔════╝ '; A2='███████╗ '; A3='██╔═══██╗'; A4='╚██████╔╝'; A5=' ╚═════╝ ' ;;
        7)
            A0='███████╗'; A1='╚════██║'; A2='    ██╔╝'; A3='   ██╔╝ '; A4='   ██║  '; A5='   ╚═╝  ' ;;
        8)
            A0=' █████╗ '; A1='██╔══██╗'; A2='╚█████╔╝'; A3='██╔══██╗'; A4='╚█████╔╝'; A5=' ╚════╝ ' ;;
        9)
            A0=' █████╗ '; A1='██╔══██╗'; A2='╚██████║'; A3=' ╚═══██║'; A4=' █████╔╝'; A5=' ╚════╝ ' ;;
        :)
            A0='   '; A1='██╗'; A2='╚═╝'; A3='██╗'; A4='╚═╝'; A5='   ' ;;
        *)
            A0=''; A1=''; A2=''; A3=''; A4=''; A5='' ;;
    esac
}

# tekst czasu → BIGLINES (6 linii, ANSI Shadow)
big_digits() {
    local text=$1 i r line fv
    local -a out=('' '' '' '' '' '')

    for ((i = 0; i < ${#text}; i++)); do
        glyph "${text:i:1}"
        for ((r = 0; r < 6; r++)); do
            fv="A$r"
            out[r]+="${!fv} "
        done
    done

    BIGLINES=("${out[@]}")
}

# --------------------------------------------------------------- dane/statystyki ---
DATA_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/gor-timer"
STATS_FILE="$DATA_DIR/sessions.tsv"
TODAY=""
TODAY_SEC=0
TODAY_CNT=0

load_today() {
    printf -v TODAY '%(%F)T' -1
    TODAY_SEC=0; TODAY_CNT=0
    [[ -r $STATS_FILE ]] || return 0
    local ts mode dur d
    while IFS=$'\t' read -r ts mode dur _; do
        case $mode in work|countdown) ;; *) continue ;; esac
        [[ $ts =~ ^[0-9]+$ && $dur =~ ^[0-9]+$ ]] || continue
        printf -v d '%(%F)T' "$ts"
        if [[ $d == "$TODAY" ]]; then
            TODAY_SEC=$((TODAY_SEC + dur))
            TODAY_CNT=$((TODAY_CNT + 1))
        fi
    done < "$STATS_FILE"
}

record_session() {
    local mode=$1 dur=$2
    mkdir -p "$DATA_DIR" 2>/dev/null || return 0
    printf '%s\t%s\t%s\n' "${EPOCHSECONDS:-$(date +%s)}" "$mode" "$dur" >> "$STATS_FILE"
    load_today
}

stats_report() {
    if [[ ! -s $STATS_FILE ]]; then
        printf '%s\n' "gor-timer — brak zapisanych sesji."
        printf '%s\n' "Uruchom pomodoro lub minutnik, a statystyki pojawią się tutaj."
        return 0
    fi

    declare -A day_sec=() day_cnt=()
    local ts mode dur d total_sec=0 total_cnt=0
    local -a recent=()

    while IFS=$'\t' read -r ts mode dur _; do
        case $mode in work|countdown) ;; *) continue ;; esac
        [[ $ts =~ ^[0-9]+$ && $dur =~ ^[0-9]+$ ]] || continue
        printf -v d '%(%F)T' "$ts"
        day_sec[$d]=$(( ${day_sec[$d]:-0} + dur ))
        day_cnt[$d]=$(( ${day_cnt[$d]:-0} + 1 ))
        total_sec=$((total_sec + dur))
        total_cnt=$((total_cnt + 1))
        recent+=("$ts|$mode|$dur")
    done < "$STATS_FILE"

    printf -v TODAY '%(%F)T' -1
    fmt_dur "${day_sec[$TODAY]:-0}"
    sesje_word "${day_cnt[$TODAY]:-0}"; local today_word=$SES

    echo
    printf '%s\n' "${BOLD}${CYN}gor-timer — statystyki${RST}"
    printf '%s\n\n' "${GRY}skupienie: pomodoro + minutnik${RST}"

    printf '  Dziś:        %s · %s %s\n' "$FDUR" "${day_cnt[$TODAY]:-0}" "$today_word"
    fmt_dur "$total_sec"
    sesje_word "$total_cnt"
    printf '  Razem:       %s · %s %s\n\n' "$FDUR" "$total_cnt" "$SES"

    # ostatnie 7 dni
    local max=1 sec cnt day_ts wd label bar_w=22 filled empty
    local -a days=()
    for ((i = 6; i >= 0; i--)); do
        day_ts=$((EPOCHSECONDS - i * 86400))
        printf -v d '%(%F)T' "$day_ts"
        sec=${day_sec[$d]:-0}; cnt=${day_cnt[$d]:-0}
        ((sec > max)) && max=$sec
        printf -v wd '%(%a)T' "$day_ts"
        printf -v label '%(%d.%m)T' "$day_ts"
        days+=("$d|$wd|$label|$sec|$cnt")
    done

    printf '  %s\n' "${DIM}ostatnie 7 dni${RST}"
    local entry dd wdl lab secc cntc
    for entry in "${days[@]}"; do
        IFS='|' read -r dd wdl lab secc cntc <<< "$entry"
        filled=$((secc * bar_w / max)); ((filled > bar_w)) && filled=bar_w
        printf -v bar '%*s' "$filled" ''; bar=${bar// /█}
        empty=$((bar_w - filled))
        printf -v sp '%*s' "$empty" ''; sp=${sp// /░}
        fmt_dur "$secc"
        sesje_word "$cntc"
        printf '  %s %s  %s%s%s%s%s%s  %6s · %s %s\n' \
            "$wdl" "$lab" "$GRN" "$bar" "$RST" "$GRY" "$sp" "$RST" "$FDUR" "$cntc" "$SES"
    done

    echo
    printf '  %s\n' "${DIM}ostatnie sesje${RST}"
    local n=${#recent[@]} start=0 i
    ((n > 5)) && start=$((n - 5))
    for ((i = start; i < n; i++)); do
        IFS='|' read -r ts mode dur <<< "${recent[i]}"
        local hm mlab
        printf -v hm '%(%H:%M)T' "$ts"
        case $mode in
            work)      mlab="praca" ;;
            countdown) mlab="minutnik" ;;
            *)         mlab=$mode ;;
        esac
        fmt_dur "$dur"
        printf '  %s  %-8s %s\n' "$hm" "$mlab" "$FDUR"
    done
    echo
}

# --------------------------------------------------------------- powiadomienia ---
notify_end() {
    local title=$1 body=$2
    if ((NOTIFY)) && command -v notify-send >/dev/null 2>&1; then
        notify-send -a gor-timer -i appointment-soon "$title" "$body" >/dev/null 2>&1 &
    fi
}

play_end() {
    ((SOUND)) || return 0
    if command -v canberra-gtk-play >/dev/null 2>&1; then
        canberra-gtk-play -i alarm-clock-elapsed >/dev/null 2>&1 &
    elif command -v pw-play >/dev/null 2>&1 && [[ -r /usr/share/sounds/freedesktop/stereo/complete.oga ]]; then
        pw-play /usr/share/sounds/freedesktop/stereo/complete.oga >/dev/null 2>&1 &
    elif command -v aplay >/dev/null 2>&1 && [[ -r /usr/share/sounds/alsa/Front_Center.wav ]]; then
        aplay /usr/share/sounds/alsa/Front_Center.wav >/dev/null 2>&1 &
    fi
    printf '\a'
}

# ------------------------------------------------------------------- stan ---
RUNNING=1
FINISHED=0
PHASE="work"          # work | break | long
PHASE_TOTAL=0         # sekundy bieżącej fazy
REMAIN_MS=0
ELAPSED_MS=0
CYCLE_DONE=0
LAST_LAP_MS=0
declare -a LAPS=()

LIVE=0
W=80; H=24
OUT=""

phase_color() {
    case "$MODE:$PHASE" in
        pomodoro:work) PCOL=$MAG ;;
        pomodoro:break) PCOL=$GRN ;;
        pomodoro:long) PCOL=$BLU ;;
        countdown:*) PCOL=$CYN ;;
        stopwatch:*) PCOL=$YEL ;;
        *) PCOL=$WHT ;;
    esac
}

phase_label() {
    case $MODE in
        stopwatch) PLABEL="STOPER" ;;
        countdown) PLABEL="MINUTNIK" ;;
        pomodoro)
            case $PHASE in
                work)  PLABEL="PRACA" ;;
                break) PLABEL="PRZERWA" ;;
                long)  PLABEL="DŁUGA PRZERWA" ;;
            esac ;;
    esac
}

set_phase() {
    local ph=$1
    PHASE=$ph
    case $MODE in
        pomodoro)
            case $ph in
                work)  PHASE_TOTAL=$WORK_SEC ;;
                break) PHASE_TOTAL=$BREAK_SEC ;;
                long)  PHASE_TOTAL=$LONG_SEC ;;
            esac ;;
        countdown) PHASE_TOTAL=$DUR_SEC ;;
    esac
    REMAIN_MS=$((PHASE_TOTAL * 1000))
    FINISHED=0
    RUNNING=1
}

# --------------------------------------------------------------- przejścia ---
phase_end() {
    local next title body
    case $MODE in
        countdown)
            RUNNING=0; FINISHED=1
            record_session countdown "$PHASE_TOTAL"
            fmt_dur "$PHASE_TOTAL"
            notify_end "Koniec minutnika" "Minęło $FDUR."
            play_end
            ;;
        pomodoro)
            if [[ $PHASE == work ]]; then
                record_session work "$PHASE_TOTAL"
                CYCLE_DONE=$((CYCLE_DONE + 1))
                if ((CYCLE_DONE % CYCLES == 0)); then
                    next=long
                    title="Długa przerwa"
                    fmt_dur "$LONG_SEC"; body="Odpocznij $FDUR — jesteś po $CYCLES cyklach."
                else
                    next=break
                    title="Czas na przerwę"
                    fmt_dur "$BREAK_SEC"; body="Krótka przerwa: $FDUR."
                fi
            else
                next=work
                title="Wracamy do pracy"
                fmt_dur "$WORK_SEC"; body="Skupienie: $FDUR."
            fi
            notify_end "$title" "$body"
            play_end
            set_phase "$next"
            ;;
        stopwatch)
            RUNNING=0
            ;;
    esac
}

skip_phase() {
    case $MODE in
        countdown)
            REMAIN_MS=0; RUNNING=0; FINISHED=1
            ;;
        pomodoro)
            if [[ $PHASE == work ]]; then
                # pominięta praca nie liczy się do cykli
                set_phase break
            else
                set_phase work
            fi
            ;;
        stopwatch) ;;
    esac
}

reset_phase() {
    case $MODE in
        stopwatch)
            ELAPSED_MS=0; LAST_LAP_MS=0; LAPS=(); RUNNING=0 ;;
        countdown)
            REMAIN_MS=$((PHASE_TOTAL * 1000)); FINISHED=0; RUNNING=1 ;;
        pomodoro)
            REMAIN_MS=$((PHASE_TOTAL * 1000)); ;;
    esac
}

toggle_run() {
    if ((FINISHED)) && [[ $MODE == countdown ]]; then
        REMAIN_MS=$((PHASE_TOTAL * 1000)); FINISHED=0; RUNNING=1
    else
        RUNNING=$((1 - RUNNING))
    fi
}

add_lap() {
    [[ $MODE == stopwatch ]] || return 0
    LAPS+=("$(( (ELAPSED_MS - LAST_LAP_MS) / 1000 ))")
    LAST_LAP_MS=$ELAPSED_MS
}

# ------------------------------------------------------------------ render ---
get_size() {
    if [[ ${GOR_TIMER_COLS:-} =~ ^[0-9]+$ ]]; then W=$GOR_TIMER_COLS
    elif [[ -t 1 ]]; then W=$(tput cols 2>/dev/null || echo 80)
    else W=80; fi
    if [[ ${GOR_TIMER_LINES:-} =~ ^[0-9]+$ ]]; then H=$GOR_TIMER_LINES
    elif [[ -t 1 ]]; then H=$(tput lines 2>/dev/null || echo 24)
    else H=24; fi
    ((W < 40)) && W=40
    ((H < 14)) && H=14
}

add_center() {
    local s=$1 vis n
    vis=${s//$'\e'\[*([0-9;])m/}
    n=$(( (W - ${#vis}) / 2 ))
    ((n < 0)) && n=0
    printf -v _pad '%*s' "$n" ''
    OUT+="${_pad}${s}"$'\n'
}

render() {
    get_size
    phase_color
    phase_label

    local secs
    if [[ $MODE == stopwatch ]]; then
        secs=$((ELAPSED_MS / 1000))
    else
        secs=$(( (REMAIN_MS + 999) / 1000 ))
    fi
    fmt_clock "$secs"

    big_digits "$TIMESTR"
    # na bardzo wąskim terminalu duży font się nie zmieści — zwykły zapis
    if (( ${#BIGLINES[0]} > W - 2 )); then
        BIGLINES=("$TIMESTR")
    fi

    # układ pionowy
    local digits_h=${#BIGLINES[@]}
    local total_lines=$((8 + digits_h))
    local top_pad=0
    ((total_lines < H)) && top_pad=$(( (H - total_lines) / 2 ))

    OUT=""
    local i
    for ((i = 0; i < top_pad; i++)); do OUT+=$'\n'; done

    # nagłówek fazy
    local head="${BOLD}${PCOL}${PLABEL}${RST}"
    if [[ $MODE == pomodoro ]]; then
        local done_n=$((CYCLE_DONE % CYCLES))
        if [[ $PHASE == long ]] && ((done_n == 0)); then done_n=$CYCLES; fi
        head+="   ${DIM}cykl ${done_n}/${CYCLES}${RST}"
        if ((CYCLES <= 10)); then
            local dots="" j
            for ((j = 0; j < CYCLES; j++)); do
                if ((j < done_n)); then dots+="${PCOL}●${RST}"; else dots+="${GRY}○${RST}"; fi
            done
            head+="  ${dots}"
        fi
    fi
    ((RUNNING == 0 && FINISHED == 0)) && head+="   ${YEL}PAUZA${RST}"

    add_center "$head"
    OUT+=$'\n'

    # cyfry
    local line col=$PCOL
    ((FINISHED)) && col=$RED
    for line in "${BIGLINES[@]}"; do
        add_center "${BOLD}${col}${line}${RST}"
    done
    OUT+=$'\n'

    # pasek / stan
    if [[ $MODE == stopwatch ]]; then
        if ((RUNNING)); then add_center "${GRN}▶ działa${RST}"; else add_center "${YEL}■ zatrzymany${RST}"; fi
    else
        local pct=0
        if ((PHASE_TOTAL > 0)); then
            pct=$(( (PHASE_TOTAL * 1000 - REMAIN_MS) * 100 / (PHASE_TOTAL * 1000) ))
        fi
        ((pct < 0)) && pct=0
        ((pct > 100)) && pct=100
        local bw=$((W - 20)); ((bw > 50)) && bw=50; ((bw < 12)) && bw=12
        local fill=$((pct * bw / 100)) empty bar sp
        printf -v bar '%*s' "$fill" ''; bar=${bar// /█}
        empty=$((bw - fill))
        printf -v sp '%*s' "$empty" ''; sp=${sp// /░}
        local bcol=$PCOL
        ((FINISHED)) && bcol=$RED
        add_center "${bcol}${bar}${RST}${GRY}${sp}${RST}  ${BOLD}${pct}%${RST}"
    fi

    # linia informacyjna
    local info=""
    if ((FINISHED)); then
        info="${BOLD}${RED}KONIEC${RST}  ${DIM}r — od nowa · q — wyjście${RST}"
    elif [[ $MODE == stopwatch ]]; then
        if ((${#LAPS[@]})); then
            local laps="" k start=0
            ((${#LAPS[@]} > 3)) && start=$(( ${#LAPS[@]} - 3 ))
            for ((k = start; k < ${#LAPS[@]}; k++)); do
                fmt_clock "${LAPS[k]}"
                laps+="${TIMESTR} "
            done
            info="${DIM}międzyczasy:${RST} ${laps% }"
        else
            info="${DIM}l — zapisz międzyczas${RST}"
        fi
    elif ((RUNNING)); then
        local end_epoch=$(( EPOCHSECONDS + (REMAIN_MS + 999) / 1000 ))
        local end_hm
        printf -v end_hm '%(%H:%M)T' "$end_epoch"
        info="${DIM}koniec o ${end_hm}${RST}"
    else
        info="${YEL}wstrzymane${RST}"
    fi
    add_center "$info"

    # dzisiejsze statystyki
    fmt_dur "$TODAY_SEC"
    sesje_word "$TODAY_CNT"
    local stat_line="${DIM}dziś: ${FDUR} · ${TODAY_CNT} ${SES}${RST}"
    if ((TODAY_SEC == 0)); then stat_line="${DIM}dziś: jeszcze nic${RST}"; fi
    add_center "$stat_line"
    OUT+=$'\n'

    # stopka (skracana na wąskim terminalu)
    local foot
    if ((W >= 66)); then
        foot="space start/pauza · s pomiń · r reset · q wyjście"
        [[ $MODE == stopwatch ]] && foot="space start/pauza · l międzyczas · r reset · q wyjście"
    elif ((W >= 46)); then
        foot="space pauza · s pomiń · r reset · q wyjście"
        [[ $MODE == stopwatch ]] && foot="space pauza · l międzyczas · q wyjście"
    else
        foot="space · s · r · q"
    fi
    ((FINISHED)) && foot="r od nowa · q wyjście"
    add_center "${GRY}${foot}${RST}"
}

draw_live() {
    printf '\e[H%s\e[J' "$OUT"
}

# --------------------------------------------------------------------- main ---
cleanup() {
    if ((LIVE)); then
        printf '\e[?25h\e[0m\e[?1049l'
        LIVE=0
    fi
}

# --- argumenty ---
DUR_SEC=0
while (($#)); do
    case "$1" in
        -w|--stopwatch) MODE=stopwatch; shift ;;
        --stats)        STATS_ONLY=1; shift ;;
        --once)         ONCE=1; shift ;;
        --no-color)     COLOR=0; palette; shift ;;
        --no-notify)    NOTIFY=0; shift ;;
        --no-sound)     SOUND=0; shift ;;
        --work)
            [[ ${2:-} ]] || { echo "Brak wartości dla --work" >&2; exit 1; }
            parse_duration "$2" || { echo "Zły czas: $2" >&2; exit 1; }
            WORK_SEC=$DUR_SEC; shift 2 ;;
        --break)
            [[ ${2:-} ]] || { echo "Brak wartości dla --break" >&2; exit 1; }
            parse_duration "$2" || { echo "Zły czas: $2" >&2; exit 1; }
            BREAK_SEC=$DUR_SEC; shift 2 ;;
        --long)
            [[ ${2:-} ]] || { echo "Brak wartości dla --long" >&2; exit 1; }
            parse_duration "$2" || { echo "Zły czas: $2" >&2; exit 1; }
            LONG_SEC=$DUR_SEC; shift 2 ;;
        --cycles)
            [[ ${2:-} =~ ^[0-9]+$ ]] && ((10#$2 > 0)) || { echo "Zła liczba cykli: ${2:-}" >&2; exit 1; }
            CYCLES=$((10#$2)); shift 2 ;;
        -h|--help) usage; exit 0 ;;
        -*)
            echo "Nieznana opcja: $1" >&2
            echo "Użyj -h, aby zobaczyć pomoc." >&2
            exit 1 ;;
        *)
            parse_duration "$1" || { echo "Zły czas: $1" >&2; exit 1; }
            MODE=countdown; shift ;;
    esac
done

if ((STATS_ONLY)); then
    stats_report
    exit 0
fi

load_today

case $MODE in
    pomodoro)
        set_phase work
        CYCLE_DONE=0
        ;;
    countdown)
        set_phase countdown
        ;;
    stopwatch)
        PHASE_TOTAL=0
        REMAIN_MS=0
        ELAPSED_MS=0
        ;;
esac

if ((ONCE)); then
    render
    printf '%s' "$OUT"
    exit 0
fi

if [[ ! -t 0 || ! -t 1 ]]; then
    echo "Tryb live wymaga terminala (TTY). Użyj --once lub --stats." >&2
    exit 1
fi

LIVE=1
trap cleanup EXIT
trap 'cleanup; exit 0' INT TERM
printf '\e[?1049h\e[?25l\e[2J'

now_ms
LAST_MS=$NOW_MS
LAST_SEC=-1
NEED_DRAW=1
key=""

while :; do
    now_ms
    delta=$((NOW_MS - LAST_MS))
    LAST_MS=$NOW_MS

    if ((RUNNING)) && ((delta > 0)); then
        if [[ $MODE == stopwatch ]]; then
            ELAPSED_MS=$((ELAPSED_MS + delta))
        else
            REMAIN_MS=$((REMAIN_MS - delta))
            if ((REMAIN_MS <= 0)); then
                REMAIN_MS=0
                phase_end
                NEED_DRAW=1
            fi
        fi
    fi

    # rysuj, gdy zmieni się sekunda albo po akcji
    if [[ $MODE == stopwatch ]]; then
        cur_sec=$((ELAPSED_MS / 1000))
    else
        cur_sec=$(((REMAIN_MS + 999) / 1000))
    fi
    if ((NEED_DRAW)) || ((cur_sec != LAST_SEC)); then
        render
        draw_live
        LAST_SEC=$cur_sec
        NEED_DRAW=0
    fi

    key=""
    IFS= read -rsn1 -t 0.1 key || key=""
    case "$key" in
        q|Q) break ;;
        ' ') toggle_run; NEED_DRAW=1 ;;
        s|S) skip_phase; NEED_DRAW=1 ;;
        r|R) reset_phase; NEED_DRAW=1 ;;
        l|L) add_lap; NEED_DRAW=1 ;;
    esac
done

cleanup
if ((TODAY_SEC > 0)); then
    fmt_dur "$TODAY_SEC"
    sesje_word "$TODAY_CNT"
    printf '%s\n' "Dziś skupienie: ${FDUR} · ${TODAY_CNT} ${SES}."
fi
