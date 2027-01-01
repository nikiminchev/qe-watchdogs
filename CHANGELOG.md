# Changelog

## prusti-watch
- v0.1 (2026-12-26) - first probe loop; caught the crash of the run
  on its first probe.
- v0.2 (2026-12-26) - summary via `bash -s` heredoc (fixes output
  polluted by the remote command logger).
- v0.3 (2026-12-26) - sound, mute without restart (touch/rm file).
- v0.5 (2026-12-26) - self-composed melodies (ffmpeg synth):
  new / break / dead.
- v0.6 (2026-12-28) - public release; rho in the report; envelope
  file read on every probe (change without restart); night mode.
- v0.7 (2026-12-28) - the full orchestra: JOB DONE detection
  (final melody), dead sound, notify-send always.
- v0.7.1 (2026-12-28) - patch on the derived-report parser.
- v0.7.3 (2026-12-31) - memory across restarts: the last announced
  accuracy and convergence count are recovered from the report —
  no re-announcing, no false deltas after a laptop reboot.
- v0.8 (2026-12-31) - night mode: full silence between
  QE_QUIET_FROM/QE_QUIET_TO (default 23:00–08:00); the report
  still records everything. Also in the public edition: the
  ionic-step and JOB DONE melodies, and the self-rising
  envelope (2x hysteresis) — ported from the private
  deployment, now env-var clean (QE_ENVELOPE_FILE).


## prusti-analyze
- v0.3.3 (2027-01-01) - probe-counter grammar (1 проба, N проби);
  optional HWM line: true peak RSS of pw.x from the kernel (VmHWM),
  probed over ssh when QE_SSH_HOST is set; thresholds <=88 GB green,
  88-90 yellow, >90 red.
- v0.1 (2026-12-27) - derived report (dt/dacc/rss) from NEW lines.
- v0.2 (2026-12-28) - rho added; restart-proof accounting.
- v0.3 (2026-12-30) - adaptive dacc: scientific notation below
  0.005 Ry (readable micro-level finals).
- v0.3.1 (2026-12-30) - portable FS: -F"|" + space trimming; no
  backslashes in the script, so it survives any paste channel
  byte-for-byte.
- v0.3.2 (2026-12-31) - the ТЕКУЩО status line is born yellow:
  \033[1;33m on, \033[0m off (octal, awk-portable), so the line
  keeps its highlight in any terminal, pipe or pager. Coloring
  the viewing pipe was refuted in the field — the source must
  paint itself. First tried live during a real
  relaxation night, then synced to the canon.

## prusti-check
- v0.1.16 (2026-12-27) - current; counts started vs completed
  iterations.

## prusti-stats
- v0.1.2 - current.

## prusti-view
- v0.1 (2026-12-29) - the glance: one screen, current iteration,
  acc, pw state, rss.
\","uri":"repo://nikiminchev/qe-watchdogs/sha/951a0cf62a7f63e02ee4380e954fab77782b2f03/contents/CHANGELOG.md"},"type":"resource"}]}