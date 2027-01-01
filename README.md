# qe-watchdogs

Bash watchdogs for long Quantum ESPRESSO (`pw.x`) runs — the runs that take hours to days and would otherwise be watched by a human with `tail`.

Co-developed by Nikolay Minchev with Vibe (Mistral AI, GLM). Field-tested on a real 438-atom DFT interface relaxation (ZrO₂ film on a corund substrate) — a first SCF cycle of ~30 iterations over a full day.

## The five dogs

| Script | Where it runs | What it does |
|---|---|---|
| `qe-check.sh` | on the compute host | One-probe health check: OK/WARN/FAIL verdict, convergence diagnosis (MIN / SLOSH / DIV_CAND / DIV_CONF), clock estimate for the current iteration, hash-chained audit record (`checkpoint-chain.jsonl`), fail-closed. Call with `source`. |
| `qe-stats.sh` | on the compute host | Convergence statistics: iteration table with deltas and tempos, the envelope-of-minima projection (honest under oscillation), a raw geometric tempo for comparison, expected hours to threshold. Reads only the log. |
| `prusti-watch.sh` | on your laptop | A night watcher with a voice: probes the compute host over SSH, appends a timestamped report, plays a melody on every new SCF accuracy value, a fanfare when it breaks below a known envelope, writes a summary when `pw.x` exits. Never stops or restarts anything. |
| `prusti-analyze.sh` | on your laptop | Derived view of the report: Δt and Δaccuracy per iteration, RSS envelope per iteration, current status line. Pure awk. |
| `prusti-view.sh` | on your laptop | The view loop with a name: runs `prusti-analyze.sh` once a minute, guarded by a pidfile (no duplicate loops), visible in `ps` by name, survives terminal close. Replaces the raw `while true; do …; done &` one-liner, which dies with its terminal, masquerades as a bare `bash` in `ps`, and silently allows duplicates. |

## Quick start

```bash
# on the compute host
QE_LOG=~/run/pw.log QE_OUTDIR=~/run/out source qe-check.sh
bash qe-stats.sh

# on your laptop
export QE_SSH_HOST=server           # required
export QE_ENVELOPE=49.95507300      # optional: fanfare below this value
setsid nohup prusti-watch.sh >/dev/null 2>&1 &
bash prusti-analyze.sh              # view the derived timeline
```

All paths are environment variables (`QE_HOME`, `QE_LOG`, `QE_OUTDIR`, `QE_PREFIX`, `QE_REMOTE_LOG`, `QE_REMOTE_DIR`, `QE_POLL_SEC`, `QE_TARGET_ITER`, `QE_THR`); defaults live under `~/qe-watchdogs`. The full legend — every `QE_*` variable, its meaning, its default and which dog reads it — is in **[docs/variables.md](docs/variables.md)**. Mute without restart: `touch ~/qe-watchdogs/prusti-mute`. Swap a melody by overwriting the `.oga` file.

For the compute host side — what to do when `pw.x` dies or the server reboots — see the **[restart playbook](docs/restart.md)**. Every variable named anywhere is defined once in the **[variable reference](docs/variables.md)**. For the question every long run eventually asks — *when does this finish?* — see **[convergence forecasting with ρ](docs/forecast.md)**.

## Restart after a reboot (laptop side)

A laptop reboot costs exactly two commands. The run on the compute host never notices; the report, the derived view and the whole timeline survive on disk. `prusti-analyze` computes Δt and Δaccuracy across the gap, and the watcher writes a START line that marks it honestly.

```bash
nohup bash ~/qe-watchdogs/prusti-watch.sh >> ~/qe-watchdogs/watch.log 2>&1 &
nohup bash ~/qe-watchdogs/prusti-view.sh  >> ~/qe-watchdogs/view.log  2>&1 &
# optional, in a spare terminal:
tail -F ~/qe-watchdogs/prusti-derived.txt
```

Verify: `pgrep -af 'prusti-watch|prusti-view'` should show exactly one of each. Two rules: never reboot mid-judgment — wait for the current accuracy value to land in the report first; and the first ρ (orders of magnitude per iteration) after a restart has no clean predecessor, so it is "fatherless" — the next one restores the chain.

## What they encode (the real value)

The scripts are simple bash and awk; the interesting part is the empirical rule set they carry, bought with days of a real run:

- **One bounce up is not sloshing.** WARN only on a mode change, never on a single rise.
- **Consecutive rises can be a wind-up before a breakthrough.** In the reference run, 32.33 Ry rose three times in a row — and the very next iteration broke through to 9.18. `DIV_CONF` therefore never advises a restart on its own; only if the *next* iteration also fails to set a new minimum.
- **The envelope of minima is the honest measure under oscillation.** The raw geometric tempo measures the wobbling, not the progress.
- **A server-side command logger can pollute parsed ssh output.** The clean path for parsing is `ssh host 'bash -s' <<heredoc`, never a command string.
- **The summary never judges.** It collects the raw materials; the verdict is yours. And the watcher never stops or restarts the run — it only watches and writes.

Script output is in Bulgarian, by the author's convention.

## Honest limitations

- No novelty is claimed: these are field instruments from one project, not a framework.
- Versions here are the working versions as deployed (qe-check v0.1.16, qe-stats v0.1.2, prusti-watch v0.6 with night-silence mode, prusti-analyze v0.2 with ρ); paths were generalized for publication, behaviour is unchanged.
- The convergence diagnosis encodes the mixing behaviour of one interface system (local-TF mixing, β = 0.1); other systems may wobble differently.

## Infrastructure & how to help

The compute server behind the reference run has 96 GB DDR4 (four DIMMs, AM4), and the heaviest calculations already peak at 81 GB — swap is one bad day away. The platform ceiling is 128 GB, reached by replacing the two smallest DIMMs.

**Needed: 2× 32 GB DDR4 UDIMM (3200 MHz, ECC or non-ECC).** If an upgrade left you with spare modules, they have a home here — open a GitHub issue. Donated hardware is credited by name in the run reports, with consent.

## License

MPL-2.0. Documentation and scripts are © Nikolay Minchev, co-developed with Vibe (Mistral AI, GLM), released under the Mozilla Public License 2.0.

---

#qe-watchdogs (български)

Пазачи на дълги Quantum ESPRESSO изпълнения — пет bash скрипта, родени от реална 438-атомна релаксация на интерфейс и нейните нощни смени. Проверка на живо с присъда и хеш-верига (`qe-check`), статистика на конвергенцията с обвивката на минимумите (`qe-stats`), нощен наблюдател с глас, фанфари и нощен режим на тишина (`prusti-watch`), производният му поглед (`prusti-analyze`) и цикълът за гледане с име (`prusti-view`). Три документа пазят знанието: какво да правиш при срив ([restart playbook](docs/restart.md)), какво значи всяка променлива ([variable reference](docs/variables.md)) и кога свършва run-ът ([convergence forecasting](docs/forecast.md)). Тайните са вкъщи: нито едно име на машина, нито един частен път. MPL-2.0.

**Инфраструктура и как да помогнете:** изчислителният сървър зад еталонния run е с 96 GB DDR4 (четири модула, AM4), а най-тежките сметки вече пикират на 81 GB — суапът е на един лош ден разстояние. Таванът на платформата е 128 GB, достига се със смяна на двата най-малки модула. **Търсим: 2× 32 GB DDR4 UDIMM (3200 MHz, ECC или не).** Ако ъпгрейд ви е оставил модули без работа — тук те имат дом; пишете през GitHub issue. Дареното се кредитира по име в рапортите, с ваше съгласие.
