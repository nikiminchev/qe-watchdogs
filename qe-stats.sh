#!/bin/bash
# qe-stats v0.1.2 (public edition) — convergence statistics of the current
# pw.x run. Reads only the log; never touches the execution.
# v0.1.0: iteration/accuracy/delta/tempo table + summaries + raw projection.
# v0.1.1: a second projection BY THE ENVELOPE OF MINIMA (the sequence of
#         true new minima): tempo between breakthroughs + number of
#         breakthroughs to the threshold + average cost of a breakthrough
#         in iterations. More honest under oscillation.
# v0.1.2: (a) expected hours to threshold — the mean iteration duration is
#             extracted from the log ("total cpu time" lines);
#         (b) corridor of the last 3 values (amplitude);
#         (c) the table header states which threshold it reads.
# The public edition replaces hard-coded paths/threshold with environment
# variables; the logic is unchanged. Output is in Bulgarian.
#
# QE_LOG  (optional) pw.x log file (default: $QE_HOME/run.log)
# QE_THR  (optional) convergence threshold in Ry (default: 1.0E-06)
VER=0.1.2
QE_HOME_DIR="${QE_HOME:-$HOME/qe-watchdogs}"
LOG="${QE_LOG:-$QE_HOME_DIR/run.log}"
THR="${QE_THR:-0.000001}"   # convergence threshold, Ry

echo "qe-stats v$VER — $(date '+%H:%M:%S') локално ($(date -u '+%H:%M:%S') UTC)"
echo

# mean iteration duration (seconds) from the accumulated time in the log
AVG_ITER_S=$(awk '
  { if ($0 ~ /iteration #/) n++ }
  /total cpu time/ {
    for (i = 1; i <= NF; i++) if ($i ~ /^[0-9]+\.?[0-9]*$/ && $(i-1) == "is") { t = $i }
  }
  END {
    if (n > 1 && t > 0) printf "%.1f", t / n
  }
' "$LOG" 2>/dev/null)

grep "estimated scf accuracy" "$LOG" 2>/dev/null | awk '{print $(NF-1)}' | awk -v THR="$THR" -v AVG_ITER_S="$AVG_ITER_S" '
BEGIN { mn = 1e300; mx = -1e300; env = 1e300; k = 0 }
{
  v[NR] = $1; s += $1
  if ($1 < mn) mn = $1
  if ($1 > mx) mx = $1
  if (NR > 1) {
    d[NR] = $1 - v[NR-1]
    r[NR] = $1 / v[NR-1]
  }
  # envelope of minima: every TRUE new minimum
  if ($1 < env) { env = $1; envN[++k] = $1; envI[k] = NR }
}
END {
  if (NR == 0) { print "  (няма данни за точност в лога)"; exit }
  n = NR
  print "  ИТЕРАЦИОННА ТАБЛИЦА (завършени итерации: " n "; праг: " sprintf("%.1E", THR) " Ry)"
  print "  ----------------------------------------------------------"
  for (i = 1; i <= n; i++) {
    line = sprintf("  итерация %2d: %13.8f Ry", i, v[i])
    if (i > 1) line = line sprintf("   Δ %+11.5f   %7.1f% от предходната", d[i], r[i]*100)
    else        line = line "   (старт)"
    print line
  }
  print "  ----------------------------------------------------------"
  printf "  завършени итерации: %d\n", n
  printf "  текуща точност:     %s Ry\n", sprintf("%.8f", v[n])
  printf "  минимум досега:      %s Ry\n", sprintf("%.8f", mn)
  printf "  общ спад от старта: %s%%\n", sprintf("%.1f", (1 - v[n]/v[1])*100)

  # corridor of the last 3 (the same indicator the probe marker shows)
  if (n >= 3) {
    lo = v[n]; hi = v[n]
    for (i = n-2; i <= n; i++) { if (v[i] < lo) lo = v[i]; if (v[i] > hi) hi = v[i] }
    printf "  коридор посл. 3:    %.8f – %.8f Ry (амплитуда %.2f)\n", lo, hi, hi-lo
  }

  # ENVELOPE OF MINIMA
  print ""
  print "  ОБВИВКА НА МИНИМИТЕ (нови минимуми: " k ")"
  print "  ----------------------------------------------------------"
  lgr = 0; kr = 0
  for (j = 1; j <= k; j++) {
    line = sprintf("    пробив %d: итерация %2d → %13.8f Ry", j, envI[j], envN[j])
    if (j > 1) {
      er = envN[j] / envN[j-1]
      line = line sprintf("   × %.3f от предходния", er)
      lgr += log(er); kr++
    }
    print line
  }
  print "  ----------------------------------------------------------"
  if (kr > 0) {
    pe = exp(lgr/kr)
    printf "  темп между пробивите: всеки × %.3f от предходния\n", pe
    if (pe < 1 && mn > THR) {
      bp = log(THR/mn) / log(pe)
      spacing = (envI[k] - envI[1]) / (k - 1)
      remain_it = bp * spacing
      printf "  ПРОЕКЦИЯ (обвивка): %s пробива до прага,\n", sprintf("%.0f", bp)
      printf "  при ~%.1f итерации/пробив → още ~%.0f итерации (общо ~%.0f от старта)\n", spacing, remain_it, envI[k] + remain_it
      if (AVG_ITER_S+0 > 0) {
        remain_h = remain_it * AVG_ITER_S / 3600
        printf "  средна итерация: %.1f мин → ОЧАКВАНИ ЧАСОВЕ до прага: ~%.1f\n", AVG_ITER_S/60, remain_h
      } else {
        print "  (средната продължителност на итерация не е намерена в лога — часовете не се броят наум)"
      }
    } else if (mn <= THR) {
      print "  прагът е достигнат!"
    }
  }

  # RAW PROJECTION (for comparison; lies under oscillation)
  print ""
  kk = 0; lg = 0
  for (i = n; i > 1 && kk < 5; i--) { lg += log(r[i]); kk++ }
  if (kk > 0) {
    p = exp(lg/kk)
    printf "  суров темп (посл. %d стъпки): × %.3f/итерация", kk, p
    if (p < 1 && v[n] > THR) {
      printf "  → праг след ~%.0f итерации\n", log(THR/v[n])/log(p)
      print "  (обвивката е по-честният измервател при осцилация)"
    } else {
      print "  (при темп ≥ 1 суровата прогноза е безсмислена)"
    }
  }
}
'
