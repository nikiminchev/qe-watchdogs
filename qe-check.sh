#!/bin/bash
# qe-check v0.1.16 (public edition) — one-probe health check of a running
# Quantum ESPRESSO (pw.x) execution, in IIOS conventions:
# versioned, hash-chained records; OK/WARN/FAIL verdict; fail-closed
# (FAIL = non-zero exit). Call it with `source` (it uses `return`).
#
# v0.1.11: the NEW / NOTHING-NEW marker is centred on the line.
# v0.1.12: the marker is framed with blank lines and ── decoration.
# v0.1.13: separated modes MIN/SLOSH/DIV_CAND/DIV_CONF (sloshing =
#   alternation, not 2 consecutive rises); advice executable only via
#   restart; WARN is counted only on a MODE CHANGE; exit via return —
#   source the script, do not run it with bash.
# v0.1.14: explicit return 0 on success.
# v0.1.15: DIV_CONF does not advise a restart immediately — consecutive
#   rises can be a big wind-up followed by a breakthrough (one real case:
#   32.33 → 9.18 Ry on the very next iteration); restart only if the NEXT
#   iteration also fails to set a new minimum; label "BREAKTHROUGH AFTER
#   WIND-UP" on MIN directly after DIV.
# v0.1.16: NEW: clock estimate for the end of the current iteration
#   ("expected end of iteration N: ~HH:MM"). Mean duration = total cpu
#   time / completed iterations from the log (includes initialization,
#   ~1-2 min overestimate for few iterations); iteration start = the
#   earliest ts in the chain with the current iter (first sighting, not
#   the physical start — accurate to a few minutes). If the iteration is
#   already longer than the mean, the line says so honestly.
#
# The public edition replaces hard-coded paths with environment variables;
# the logic is unchanged. Output is in Bulgarian by the author's convention.
#
# QE_HOME   (optional) base dir (default: $HOME/qe-watchdogs)
# QE_LOG    (optional) pw.x log file      (default: $QE_HOME/run.log)
# QE_OUTDIR (optional) pw.x outdir        (default: $QE_HOME/out)
# QE_PREFIX (optional) run prefix          (default: pw)
VER=0.1.16
QE_HOME_DIR="${QE_HOME:-$HOME/qe-watchdogs}"
LOG="${QE_LOG:-$QE_HOME_DIR/run.log}"
OUTDIR="${QE_OUTDIR:-$QE_HOME_DIR/out}"
PREFIX="${QE_PREFIX:-pw}"
SAVE=$OUTDIR/$PREFIX.save
CHAIN="${QE_CHAIN:-$QE_HOME_DIR/checkpoint-chain.jsonl}"
STATE="${QE_STATE:-$QE_HOME_DIR/qe-check.state}"
WARNS=0; FAILS=0
ok()   { echo "  OK   $1"; }
warn() { echo "  WARN $1"; WARNS=$((WARNS+1)); }
fail() { echo "  FAIL $1"; FAILS=$((FAILS+1)); }

TLOC=$(date '+%H:%M:%S')
TUTC=$(date -u '+%H:%M:%S')
COLS=$(tput cols 2>/dev/null); [ -z "$COLS" ] && COLS=80

PID=$(pgrep -x pw.x | head -1)
ITER=$(grep -c "iteration #" "$LOG" 2>/dev/null); [ -z "$ITER" ] && ITER=0
VALS=$(grep "estimated scf accuracy" "$LOG" 2>/dev/null | awk '{print $(NF-1)}')
ACC=$(echo "$VALS" | tail -1)
MIN=$(echo "$VALS" | sort -g | head -1)
W3=$(echo "$VALS" | tail -3)
WMAX=$(echo "$W3" | sort -g | tail -1)
WMIN=$(echo "$W3" | sort -g | head -1)

# NEW / NOTHING-NEW marker vs the previous probe — centred, framed
OLD_ITER=""; OLD_ACC=""; OLD_MODE="CALM"
if [ -f "$STATE" ]; then
  OLD_ITER=$(sed -n 's/^iter=//p' "$STATE")
  OLD_ACC=$(sed -n 's/^acc=//p' "$STATE")
  OLD_MODE=$(sed -n 's/^mode=//p' "$STATE"); [ -z "$OLD_MODE" ] && OLD_MODE=CALM
fi
if [ "$ITER" != "$OLD_ITER" ] || [ "$ACC" != "$OLD_ACC" ]; then
  NEW=yes; MARK="── НОВО ──"
else
  NEW=no; MARK="── НИЩО НОВО ──"
fi
echo "Час на извадката: $TLOC ($TUTC UTC)"
echo
printf '%*s\n' $(( (COLS + ${#MARK}) / 2 )) "$MARK"
echo

if [ -n "$PID" ]; then ok "pw.x работи (PID $PID)"; else fail "pw.x не работи"; fi
if [ -f "$LOG" ]; then ok "логът е налице"; else fail "логът липсва: $LOG"; fi
if [ -d "$OUTDIR" ]; then ok "outdir съществува: $OUTDIR"; else fail "outdir липсва: $OUTDIR"; fi

CD="$SAVE/charge-density.dat"
if [ -d "$SAVE" ] && [ -f "$CD" ]; then
  ok "крайният checkpoint е налице: charge-density.dat $(du -h "$CD" | cut -f1), sha256:$(sha256sum "$CD" | cut -c1-12)"
elif [ -n "$PID" ]; then
  ok ".save още не е записан (очаквано: записва се в края на изпълнението)"
else
  fail "изпълнението е спряло, а крайният checkpoint (.save) липсва"
fi

if [ -f "$OUTDIR/$PREFIX.wfc" ]; then
  ok "wfc на диска: $(du -h "$OUTDIR/$PREFIX.wfc" | cut -f1)"
fi

ok "стартирани итерации: $ITER"

# --- v0.1.16: expected end of the current iteration ---
if [ -n "$PID" ] && [ "$ITER" -gt 1 ]; then
  CPUT=$(grep "total cpu time" "$LOG" 2>/dev/null | tail -1 | awk '{for(i=1;i<=NF;i++) if($(i)=="is"){t=$(i+1)}} END{printf "%.0f", t+0}')
  CURTS=$(grep "\"iter\":$ITER," "$CHAIN" 2>/dev/null | head -1 | sed -n 's/.*"ts":"\([0-9T:+Z-]*\)".*/\1/p')
  if [ -n "$CPUT" ] && [ "$CPUT" -gt 0 ] && [ -n "$CURTS" ]; then
    AVG_S=$(( CPUT / ITER ))
    START_S=$(date -d "$CURTS" +%s 2>/dev/null)
    if [ -n "$START_S" ] && [ "$START_S" -gt 0 ]; then
      ELAP_S=$(( $(date +%s) - START_S ))
      REM_S=$(( AVG_S - ELAP_S ))
      if [ "$REM_S" -gt 0 ]; then
        ok "очакван край на итерация $ITER: ~$(date -d "@$(( $(date +%s) + REM_S ))" '+%H:%M') (след ~$(( REM_S / 60 )) мин)"
      else
        ok "итерация $ITER върви вече $(( ELAP_S / 60 )) мин — по-дълга от средната (~$(( AVG_S / 60 )) мин); край не се познава"
      fi
    fi
  fi
fi

MODE=CALM
if [ -n "$ACC" ]; then
  # --- diagnosis with modes MIN / SLOSH / DIV_CAND / DIV_CONF ---
  NVAL=$(echo "$VALS" | wc -l)
  RISES=$(echo "$VALS" | awk '{if(NR>1 && $1>prev){c++} else {c=0}; prev=$1} END{print c+0}')
  ALT=$(echo "$VALS" | tail -4 | awk '{if(NR>1 && $1!=prev){d=$1-prev; if((d>0&&s<0)||(d<0&&s>0)) alt++; s=(d>0)?1:-1} prev=$1} END{print alt+0}')
  SINCE=$(echo "$VALS" | awk -v m="$MIN" '{n=NR; if($1+0==m+0) last=n} END{print (n?n-last:0)}')
  if   [ "$ACC" = "$MIN" ]; then
    MODE=MIN
  elif [ "$RISES" -ge 3 ]; then
    MODE=DIV_CONF
  elif [ "$RISES" -eq 2 ]; then
    MODE=DIV_CAND
  elif [ "$ALT" -ge 2 ] && [ "$SINCE" -ge 2 ]; then
    MODE=SLOSH
  fi

  case "$MODE" in
    MIN)
      if [ "$OLD_MODE" = "DIV_CAND" ] || [ "$OLD_MODE" = "DIV_CONF" ]; then
        ok "ПРОБИВ СЛЕД ЗАМАХ: нов минимум $MIN Ry директно след $OLD_MODE — грешка да се спира при нарастване (реален случай: 32.33 → 9.18)"
      else
        ok "нов минимум (обвивката се движи): $MIN Ry"
      fi;;
    SLOSH)
      ok "SLOSHING: редуване около $MIN Ry, $SINCE итер. без пробив; обикновено се самоизчиства — гледай амплитудата";;
    DIV_CAND)
      MSG="DIVERGENCE-кандидат: 2 поредни нараствания без нов минимум — изчакай още една итерация; на живо mixing_beta не се променя"
      if [ "$MODE" != "$OLD_MODE" ]; then warn "$MSG"; else echo "  WARN $MSG"; fi;;
    DIV_CONF)
      MSG="DIVERGENCE или голям замах: $RISES поредни нараствания, $SINCE итер. без пробив — НЕ спирай още: ако и следващата итерация не пробие нов минимум → рестарт с по-висок mixing_beta"
      if [ "$MODE" != "$OLD_MODE" ]; then warn "$MSG"; else echo "  WARN $MSG"; fi;;
    *)
      ok "минимум досега: $MIN Ry; сега $ACC Ry";;
  esac

  if [ "$NVAL" -ge 3 ]; then
    AMP=$(awk -v a="$WMAX" -v b="$WMIN" 'BEGIN{printf "%.2f", a-b}')
    ok "коридор на последните 3: $WMIN–$WMAX Ry (амплитуда $AMP)"
  fi
else
  if [ -n "$PID" ]; then warn "още няма оценка на точността (итерацията не е завършена)"; fi
fi

if [ -n "$PID" ]; then
  read RSS ELAP CPU <<<"$(ps -o rss=,etime=,%cpu= -p "$PID")"
  ok "RAM: $((RSS/1024/1024)) GB; изминало: $ELAP; CPU: $CPU%"
fi

if   [ $FAILS -gt 0 ]; then VERDICT=FAIL
elif [ $WARNS -gt 0 ]; then VERDICT=WARN
else VERDICT=OK; fi
echo "ИЗХОД (v$VER): $VERDICT  (warns=$WARNS, fails=$FAILS)  режим=$MODE"

# update the state at the END of the check
printf 'iter=%s\nacc=%s\nmode=%s\n' "$ITER" "${ACC:-none}" "$MODE" > "$STATE"

# hash chain: every record carries prev + sha256, genesis = 64 zeros
mkdir -p "$(dirname "$CHAIN")"
SEQ=$(( $( [ -f "$CHAIN" ] && wc -l < "$CHAIN" ) + 1 ))
PREV=$([ -f "$CHAIN" ] && tail -1 "$CHAIN" | sed -n 's/.*"hash":"\([0-9a-f]*\)".*/\1/p')
[ -z "$PREV" ] && PREV=$(printf '0%.0s' $(seq 64))
ACCJ=$(echo "${ACC:-none}" | tr -d '"')
MINJ=$(echo "${MIN:-none}" | tr -d '"')
AMPJ=$(echo "${AMP:-none}" | tr -d '"')
TS=$(date -u '+%Y-%m-%dT%H:%M:%SZ')
BODY=$(printf '{"seq":%d,"prev":"%s","ver":"%s","ts":"%s","new":"%s","verdict":"%s","warns":%d,"fails":%d,"iter":%s,"acc":"%s","min":"%s","amp":"%s","mode":"%s"}' "$SEQ" "$PREV" "$VER" "$TS" "$NEW" "$VERDICT" "$WARNS" "$FAILS" "$ITER" "$ACCJ" "$MINJ" "$AMPJ" "$MODE")
HASH=$(printf '%s' "$BODY" | sha256sum | cut -d' ' -f1)
echo "{\"hash\":\"$HASH\",\"body\":$BODY}" >> "$CHAIN"
echo "верига: seq=$SEQ  hash=${HASH:0:12}  prev=${PREV:0:12}  ts=$TS  ново=$NEW"
[ "$VERDICT" = FAIL ] && return 1
return 0
