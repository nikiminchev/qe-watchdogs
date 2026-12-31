#!/usr/bin/env bash
# prusti-watch.sh v0.8 (public edition) — a watchdog with a voice for long
# Quantum ESPRESSO (pw.x) runs on a remote machine.
#
# What it does:
#   * probes the remote host over SSH every QE_POLL_SEC seconds;
#   * appends a timestamped line per probe to a report file;
#   * plays a short melody on every NEW accuracy value (a completed
#     SCF iteration), and a fanfare when the value breaks below a known
#     envelope;
#   * writes a summary when pw.x exits (or the target iteration count is
#     reached) and stops;
#   * NEVER stops or restarts the run itself — it only watches and writes.
#
# History (from the original private deployment, 2026-12):
#   v0.2  summary() reads via `bash -s` heredoc — a plain ssh command
#         string lets a server-side command logger pollute the parsed
#         values; the heredoc path stays clean;
#   v0.3  sound on every NEW value; a louder one on a breakthrough;
#   v0.4  chosen voices: NEW = bell, BREAK = alarm clock, DEAD = error;
#   v0.5  self-composed melodies (ffmpeg-synthesized .oga); swap a melody
#         simply by overwriting the file — no restart needed.
#
#   v0.6  rho — convergence rate, orders of magnitude per iteration
#         rho_k = log10(acc_{k-1}/acc_k), printed on every NEW/BREAKTHROUGH
#         line. Reference points: fast regime ~0.4, flat tail ~0.1-0.15,
#         plateau ~0, new ionic step: rho<0. Born in the night of iter 137,
#         2026-12-29, tested live on a 438-atom interface relaxation.
#   v0.7  the full orchestra: a counter of 'convergence has been
#         achieved' (one melody per finished ionic step), a 'JOB DONE'
#         detector (final melody when the whole job ends normally),
#         DEAD now falls with its own melody;
#   v0.7.1 self-rising envelope: on a breakthrough at least 2x below the
#         current envelope, the envelope file is raised (hysteresis
#         keeps it from chasing noise);
#   v0.7.3 memory across restarts: the last announced accuracy and the
#         convergence count are recovered from the report — no
#         re-announcing, no false deltas after a laptop reboot;
#   v0.8  night mode: full silence between QE_QUIET_FROM and QE_QUIET_TO
#         (default 23:00–08:00). The report still records everything;
#         only the music sleeps.
#
# The public edition replaces hard-coded hosts and paths with environment
# variables; the logic is unchanged.
#
# Configuration (environment variables):
#   QE_SSH_HOST     (required) SSH alias of the machine running pw.x
#   QE_REMOTE_LOG   (optional) path of the pw.x log on the remote host
#                   (default: $HOME/run/pw.log, evaluated remotely)
#   QE_REMOTE_DIR   (optional) outdir of the run, for the .save check
#                   (default: $HOME/run/out)
#   QE_HOME         (optional) local state dir for report/summary/sounds
#                   (default: $HOME/qe-watchdogs)
#   QE_POLL_SEC     (optional) probe interval, seconds (default: 91)
#   QE_TARGET_ITER  (optional) stop and summarize at this many completed
#                   iterations (default: 9999 — i.e. run until pw.x exits)
#   QE_ENVELOPE     (optional) a known accuracy envelope in Ry; any new
#                   value below it is announced as a BREAKTHROUGH
#   QE_ENVELOPE_FILE (optional) a file holding the current envelope; it
#                   is re-read on every probe (change without restart)
#                   and is raised automatically on big breakthroughs
#   QE_QUIET_FROM   (optional) night silence starts at this hour (default 23)
#   QE_QUIET_TO     (optional) night silence ends at this hour (default 8)
#
# Mute without restart:   touch "$QE_HOME_DIR/prusti-mute"   (rm to unmute)
# The watching machine must stay awake and online.
# Script output is in Bulgarian by the author's convention.

set -u

: "${QE_SSH_HOST:?set QE_SSH_HOST (the SSH alias of the machine running pw.x)}"

SSH_HOST="$QE_SSH_HOST"
REMOTE_LOG="${QE_REMOTE_LOG:-\$HOME/run/pw.log}"
REMOTE_DIR="${QE_REMOTE_DIR:-\$HOME/run/out}"
TARGET_ITER="${QE_TARGET_ITER:-9999}"
POLL_SEC="${QE_POLL_SEC:-91}"
ENVELOPE_KNOWN="${QE_ENVELOPE:-}"
ENVELOPE_FILE="${QE_ENVELOPE_FILE:-}"
QUIET_FROM="${QE_QUIET_FROM:-23}"
QUIET_TO="${QE_QUIET_TO:-8}"
# v0.7.1: the envelope file (if any) is re-read on every probe — the
# envelope can be changed while running, and big breakthroughs raise it.
read_envelope() {
  if [ -n "$ENVELOPE_FILE" ]; then
    v="$(head -n1 "$ENVELOPE_FILE" 2>/dev/null | tr -d '[:space:]')"
    [ -n "$v" ] && ENVELOPE_KNOWN="$v"
  fi
}
MAX_FAILS=20                     # this many consecutive failed probes = stop

QE_HOME_DIR="${QE_HOME:-$HOME/qe-watchdogs}"
REPORT="$QE_HOME_DIR/prusti-report.txt"
SUMMARY="$QE_HOME_DIR/prusti-summary.txt"
mkdir -p "$QE_HOME_DIR"

stamp() { date '+%d.%m.%Y %H:%M:%S'; }
log()   { printf '%s | %s\n' "$(stamp)" "$*" >> "$REPORT"; }

# ── Probe: iter/acc/pw/save/conv/rss from the remote host in one ssh. ──
probe() {
  ssh "$SSH_HOST" QE_LOG="$REMOTE_LOG" QE_OUTDIR="$REMOTE_DIR" 'bash -s' <<'REMOTE'
if [ -n "${QE_LOG:-}" ]; then L=$(eval echo "$QE_LOG"); else L="$HOME/run/pw.log"; fi
if [ -n "${QE_OUTDIR:-}" ]; then O=$(eval echo "$QE_OUTDIR"); else O="$HOME/run/out"; fi
if [ -f "$L" ]; then
  echo "ITER=$(grep -c 'estimated scf accuracy' "$L")"
  echo "ACC=$(grep 'estimated scf accuracy' "$L" | awk '{print $(NF-1)}' | tail -1)"
else
  echo "ITER=NOLOG"; echo "ACC=-"
fi
pgrep -x pw.x >/dev/null && echo "PW=RUNNING" || echo "PW=DEAD"
ls "$O"/*.save >/dev/null 2>&1 && echo "SAVE=YES" || echo "SAVE=NO"
echo "CONVN=$(grep -c 'convergence has been achieved' "$L" 2>/dev/null)"
echo "JOBDONE=$(grep -c 'JOB DONE' "$L" 2>/dev/null)"
P=$(pgrep -x pw.x)
if [ -n "$P" ]; then ps -o rss= -p "$P" | awk '{printf "RSS=%dMB\n", $1/1024}'; else echo "RSS=-"; fi
REMOTE
}

notify() { command -v notify-send >/dev/null 2>&1 && notify-send "$1" "$2" 2>/dev/null || true; }

SND_NEW="$QE_HOME_DIR/sounds/prusti-new.oga"      # the small triumphant arpeggio
SND_BREAK="$QE_HOME_DIR/sounds/prusti-break.oga"   # the breakthrough fanfare
SND_DONE="$QE_HOME_DIR/sounds/prusti-done.oga"     # one finished ionic step
SND_FINAL="$QE_HOME_DIR/sounds/prusti-final.oga"   # the whole job ended normally
SND_DEAD="$QE_HOME_DIR/sounds/prusti-dead.oga"     # pw.x died
[ -f "$SND_DEAD" ] || SND_DEAD="/usr/share/sounds/freedesktop/stereo/dialog-error.oga"

# Sound without restart: if the mute flag file exists, stay silent.
# $1 = sound file, $2 = repetitions.
beep() {
  [ -e "$QE_HOME_DIR/prusti-mute" ] && return 0
  # v0.8: night = full silence; the report still records everything
  local h; h=$(date +%H)
  if [ "$h" -ge "$QUIET_FROM" ] || [ "$h" -lt "$QUIET_TO" ]; then return 0; fi
  local snd rep i
  snd="$1"; rep="${2:-1}"; i=0
  [ -f "$snd" ] || return 0
  while [ "$i" -lt "$rep" ]; do
    command -v paplay >/dev/null 2>&1 && paplay "$snd" 2>/dev/null || true
    i=$((i+1))
    [ "$i" -lt "$rep" ] && sleep 1
  done
  return 0
}

summary() {
  local vals min argmin n last3 lo hi amp below
  # via bash-s heredoc — clean from any server-side command logger
  vals=$(ssh "$SSH_HOST" QE_LOG="$REMOTE_LOG" 'bash -s' <<'REMOTE'
if [ -n "${QE_LOG:-}" ]; then L=$(eval echo "$QE_LOG"); else L="$HOME/run/pw.log"; fi
grep 'estimated scf accuracy' "$L" 2>/dev/null | awk '{print $(NF-1)}'
REMOTE
  ) || vals=""
  {
    echo "ПРИСЪДА — суровините за равната сметка"
    echo "Час: $(stamp)"
    echo "Целта беше: завършена итерация $TARGET_ITER."
    echo
    echo "== Обвивката по итерации (iter: точност Ry) =="
    printf '%s\n' $vals | awk '{print NR": "$0}' | sed 's/^/   /'
    echo
    n=$(printf '%s\n' $vals | wc -l)
    min=$(printf '%s\n' $vals | sort -g | head -1)
    argmin=$(printf '%s\n' $vals | awk '{if(NR==1||$0+0<m+0){m=$0;n=NR}} END{print n}')
    echo "== Показатели =="
    echo "   завършени итерации: $n"
    echo "   глобален минимум: $min Ry (iter $argmin)"
    last3=$(printf '%s\n' $vals | tail -3)
    lo=$(printf '%s\n' "$last3" | sort -g | head -1)
    hi=$(printf '%s\n' "$last3" | sort -g | tail -1)
    amp=$(awk -v a="$lo" -v b="$hi" 'BEGIN{printf "%.2f", b-a}')
    echo "   коридор на последните 3: $lo–$hi Ry (амплитуда $amp)"
    if [ -n "$ENVELOPE_KNOWN" ]; then
      below=$(printf '%s\n' $vals | awk -v e="$ENVELOPE_KNOWN" '$0+0<e+0{print NR": "$0}')
      echo
      echo "== Трите въпроса на присъдата =="
      if [ -n "$below" ]; then
        echo "   1. ПРОБИВ под $ENVELOPE_KNOWN: ДА — $below"
      else
        echo "   1. ПРОБИВ под $ENVELOPE_KNOWN: НЕ (замръзнала обвивка)"
      fi
    else
      echo
      echo "== Трите въпроса на присъдата =="
      echo "   1. обвивка не е зададена (QE_ENVELOPE) — въпросът се прескача"
    fi
    echo "   2. замръзване (min при iter $argmin от общо $n): $(awk -v a="$argmin" -v n="$n" 'BEGIN{print (n-a)" итерации след него"}')"
    echo "   3. pw.x: $FINAL_PW · .save: $FINAL_SAVE · convergence achieved: $FINAL_CONV"
    echo
    echo "Скриптът не е спирал и не е рестартирал нищо."
    echo "Присъдата е твоя."
  } > "$SUMMARY"
  log "СВОДКА: написана $SUMMARY"
  notify "Watchdog summary" "Присъдата е готова: $SUMMARY"
}

FINAL_PW="-"; FINAL_SAVE="-"; FINAL_CONV="-"; FINAL_DONE="NO"
read_envelope
log "СТАРТ: нощен наблюдател v0.8, присъда след iter $TARGET_ITER, проба на всеки $((POLL_SEC/60)) мин, envelope=${ENVELOPE_KNOWN:-none}${ENVELOPE_FILE:+ (от $ENVELOPE_FILE)}"

# v0.7.3: memory across restarts — no re-announcing (and no false deltas)
last_acc="$(grep ' acc=' "$REPORT" 2>/dev/null | tail -1 | awk '{for(i=1;i<=NF;i++)if($i~/^acc=/){sub(/^acc=/,"",$i);print $i;exit}}')"
last_convn="$(grep -o '№[0-9]*' "$REPORT" 2>/dev/null | tail -1 | tr -d '№')"
[ -n "$last_convn" ] 2>/dev/null || last_convn=0
fails=0
while true; do
  if out=$(probe 2>/dev/null); then
    fails=0
    iter=$(awk -F= '/^ITER=/{print $2}' <<<"$out")
    acc=$(awk  -F= '/^ACC=/{print $2}'  <<<"$out")
    FINAL_PW=$(awk   -F= '/^PW=/{print $2}'   <<<"$out")
    FINAL_SAVE=$(awk -F= '/^SAVE=/{print $2}' <<<"$out")
    convn=$(awk -F= '/^CONVN=/{print $2}' <<<"$out")
    [ "${convn:-0}" -gt 0 ] 2>/dev/null && FINAL_CONV=YES || FINAL_CONV=NO
    FINAL_DONE=$(awk -F= '/^JOBDONE=/{print $2}' <<<"$out")
    [ "${FINAL_DONE:-0}" -gt 0 ] 2>/dev/null && FINAL_DONE=YES || FINAL_DONE=NO
    read_envelope
    rss=$(awk -F= '/^RSS=/{print $2}' <<<"$out")

    # v0.7: an ionic step finished — the convergence counter grew
    if [ "${convn:-0}" -gt "$last_convn" ] 2>/dev/null; then
      log "СЦФ КРАЙ: convergence achieved (№$convn) при iter=$iter acc=$acc Ry (pw=$FINAL_PW save=$FINAL_SAVE)"
      notify "SCF завършена" "йонна стъпка: convergence achieved"
      beep "$SND_DONE" 1
      last_convn=$convn
    fi

    if [ "$acc" != "$last_acc" ] && [ "$acc" != "-" ] && [ -n "$acc" ]; then
      rho=$(awk -v p="$last_acc" -v a="$acc" 'BEGIN{if(p+0>0 && a+0>0) printf "%.2f", log(p/a)/log(10); else print "-"}')
      if [ -n "$ENVELOPE_KNOWN" ] && awk -v a="$acc" -v e="$ENVELOPE_KNOWN" 'BEGIN{exit !(a+0<e+0)}'; then
        log "НОВО ПРОБИВ под обвивката $ENVELOPE_KNOWN: iter=$iter acc=$acc Ry (pw=$FINAL_PW save=$FINAL_SAVE rss=$rss) ρ=$rho"
        notify "ПРОБИВ под $ENVELOPE_KNOWN!" "iter=$iter acc=$acc Ry"
        # v0.7.1: self-rising envelope — only on a jump of at least 2x
        if [ -n "$ENVELOPE_FILE" ] && awk -v a="$acc" -v e="$ENVELOPE_KNOWN" 'BEGIN{exit !(a+0 < (e+0)/2)}'; then
          echo "$acc" > "$ENVELOPE_FILE"
          log "ОБВИВКА: вдигната автоматично на $acc (скок над 2x)"
        fi
        hnow=$(date +%H)
        if [ "$hnow" -ge "$QUIET_TO" ] && [ "$hnow" -lt "$QUIET_FROM" ]; then
          beep "$SND_BREAK" 5      # day: celebrate
        else
          beep "$SND_BREAK" 1      # night: quiet big event, write it in the report
        fi
      else
        log "НОВО: iter=$iter acc=$acc Ry (pw=$FINAL_PW rss=$rss) ρ=$rho"
        notify "Нова итерация $iter" "точност $acc Ry"
        beep "$SND_NEW" 1
      fi
      last_acc=$acc
    else
      log "нищо ново: iter=$iter acc=$acc pw=$FINAL_PW rss=$rss"
    fi

    if [ "$FINAL_DONE" = "YES" ]; then
      log "ФИНАЛ: pw.x приключи нормално (JOB DONE, save=$FINAL_SAVE) — свиря финала и пиша сводка"
      notify "ФИНАЛ: процесът приключи" "JOB DONE — присъдата е готова"
      beep "$SND_FINAL" 1
      summary
      exit 0
    fi

    if [ "$FINAL_PW" = "DEAD" ]; then
      log "ВНИМАНИЕ: pw.x не работи (save=$FINAL_SAVE conv=$FINAL_CONV) — пиша сводка и спирам"
      notify "ВНИМАНИЕ: pw.x спря" "сводката е готова: $SUMMARY"
      beep "$SND_DEAD" 3
      summary
      exit 0
    fi

    if [ "$iter" -ge "$TARGET_ITER" ] 2>/dev/null; then
      log "ЦЕЛ: итерация $TARGET_ITER е завършена — присъдата е готова за сутринта"
      summary
      exit 0
    fi
  else
    fails=$((fails+1))
    log "проба неуспешна ($fails поредна): ssh не отговори; продължавам"
    if [ "$fails" -ge "$MAX_FAILS" ]; then
      log "СПИРАМ: $MAX_FAILS поредни неуспешни проби (вероятно мрежа/сървър)"
      exit 1
    fi
  fi
  sleep "$POLL_SEC"
done
","uri":"repo://nikiminchev/qe-watchdogs/sha/ae3990c59cb7d0c4ea2e2ecb5f9503344592a3d7/contents/prusti-watch.sh"},"type":"resource"}]}