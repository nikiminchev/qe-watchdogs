#!/bin/bash
# prusti-analyze.sh v0.3.2 (public edition) — derived view of a prusti-watch
# report: for every completed iteration — Δt since the previous one and
# Δaccuracy; for every iteration the RSS envelope seen by the "nothing new"
# probes between the numbers; a status line for the current iteration.
# Pure awk. Reads the report, writes the derived file. Touches nothing else.
#
# v0.3.1 (2026-12-30): portable field separator -F'|' + space trimming —
#   no backslashes in the FS, so the script survives any paste channel
#   byte-for-byte (a chat-paste once mangled the escaped-pipe variant);
#   adaptive Δacc: below 0.005 Ry the delta is printed in scientific
#   notation (-8.9e-07) instead of a meaningless -0.00.
# v0.3.2 (2026-12-31): the ТЕКУЩО status line is born yellow —\n#   \\033[1;33m on, \\033[0m off (octal, awk-portable). The line is\n#   visible in any terminal, pipe or pager it travels through.\n#   The alternative — coloring the pipe that shows the file —\n#   was refuted in the field: the source must paint itself.\n# v0.2: ρ (orders per iteration) in the summary; Δt/Δacc survive restarts.
# QE_REPORT / QE_DERIVED / QE_HOME — paths (defaults under $HOME/qe-watchdogs).

QE_HOME_DIR="${QE_HOME:-$HOME/qe-watchdogs}"
REPORT="${QE_REPORT:-$QE_HOME_DIR/prusti-report.txt}"
DERIVED="${QE_DERIVED:-$QE_HOME_DIR/prusti-derived.txt}"
awk -F'|' '
function ts(s,  a) { split(s,a,/[ .:]/); return a[1]*86400 + a[4]*3600 + a[5]*60 + a[6] }
function fmt(n)    { return (n<0 ? "-" : n "s") }
{
  sub(/^[ ]+/, "", $1); sub(/[ ]+$/, "", $1); sub(/^[ ]+/, "", $2)
  t = ts($1); rest = $2; lastT = $1; lastR = rest
  if (rest ~ /^НОВ/) {
    match(rest, /iter=[0-9]+/);  it = substr(rest,RSTART+5,RLENGTH-5)
    match(rest, /acc=[-0-9.]+/); ac = substr(rest,RSTART+4,RLENGTH-4)
    rh = "-"; if (match(rest, /ρ=[-0-9.]+/)) { rh = substr(rest, RSTART, RLENGTH); sub(/ρ=/, "", rh) }
    d  = (prevT>0 ? t-prevT : -1)
    if (prevA!="" && ac!="") {
      da = ac-prevA; ad = (da<0 ? -da : da)
      das = (ad>0 && ad<0.005 ? sprintf("%+.1e", da) : sprintf("%+.2f", da))
    } else { das = "-" }
    tag = (rest ~ /ПРОБИВ/ ? " ПРОБИВ" : "")
    printf "  %s | iter=%-3s acc=%-12s Δt=%-6s Δacc=%s ρ=%-5s%s\n", $1, it, ac, fmt(d), das, rh, tag
    if (smin!="") printf "        rss на изминалата итерация: %s–%s MB (%d проби)\n", smin, smax, scnt
    prevT=t; prevA=ac; smin=""; smax=""; scnt=0
  } else if (rest ~ /^нищо ново/) {
    match(rest, /rss=[0-9]+/); r = substr(rest,RSTART+4,RLENGTH-4)+0
    scnt++; if (smin==""||r<smin) smin=r; if (r>smax) smax=r
  } else if (rest ~ /^(СТАРТ:|ВНИМАНИЕ:|СВОДКА:)/) {
    printf "\n  %s | %s\n", $1, rest
    smin=""; smax=""; scnt=0   # v0.2: prevT/prevA се пазят — Δt/Δacc живеят през рестарти
  }
}
END {
  printf "\n\033[1;33mТЕКУЩО към последния ред: %s | %s\033[0m\n", lastT, lastR
  if (smin!="") printf "Текуща итерация досега: %d проби, rss %s–%s MB\n", scnt, smin, smax
}
' "$REPORT" > "$DERIVED"
","uri":"repo://nikiminchev/qe-watchdogs/sha/859221b66d4d472c49c20f88910e852fc2be0b5c/contents/prusti-analyze.sh"},"type":"resource"}]}