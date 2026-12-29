# Variable reference (QE_*)

The single legend for every environment variable the dogs read. Up:
[README](../README.md). Sideways: the [restart playbook](restart.md).
Nothing here knows your hostnames or directories — every path below is
a default you can override from the environment.

Two homes, one convention: `QE_HOME` is the laptop-side directory that
holds the report, the derived view, the mute switch and the sounds;
`QE_HOME_DIR` is its counterpart on the compute host (where
`qe-check.sh` writes its hash chain and state file).

## Probing & watching (laptop: prusti-watch.sh)

| Variable | Meaning | Default |
|---|---|---|
| `QE_SSH_HOST` | The compute host to probe over SSH. **Required** — the watcher has no local eyes. | none |
| `QE_REMOTE_LOG` | Absolute path of the `pw.x` log on the compute host. | under `QE_HOME_DIR` |
| `QE_REMOTE_DIR` | The outdir on the compute host (for `.save` checks). | under `QE_HOME_DIR` |
| `QE_HOME` | Laptop-side home: report, derived view, mute switch, `sounds/`. | `~/qe-watchdogs` |
| `QE_POLL_SEC` | Seconds between probes. Short enough to catch an iteration, long enough to stay polite. | 91 |
| `QE_TARGET_ITER` | Stop the watcher after this iteration (the morning-goal mechanism); set high (9999) for open-ended runs. | — |
| `QE_ENVELOPE` | Breakthrough threshold: a fanfare when accuracy breaks below it. Can also live in a file and be changed without a restart. | none |

## Derived view (laptop: prusti-analyze.sh)

| Variable | Meaning | Default |
|---|---|---|
| `QE_REPORT` | The watcher's timestamped report, the single source of truth. | `$QE_HOME/report.txt` |
| `QE_DERIVED` | Output of the analyzer: Δt, Δaccuracy, ρ, RSS envelopes per iteration. | `$QE_HOME/derived.txt` |

## Health check (compute host: qe-check.sh)

| Variable | Meaning | Default |
|---|---|---|
| `QE_LOG` | Path of the `pw.x` log. | under `QE_HOME_DIR` |
| `QE_OUTDIR` | The run's outdir (absolute — see the [restart playbook](restart.md) for why). | `./tmp` |
| `QE_PREFIX` | The run's prefix, for locating the `.save`. | — |
| `QE_HOME_DIR` | Compute-host home for the check's outputs. | `~/qe-watchdogs` |
| `QE_CHAIN` | The hash-chained audit record (`checkpoint-chain.jsonl`); genesis is 64 zeroes and the chain survives script upgrades. | under `QE_HOME_DIR` |
| `QE_STATE` | File remembering the previous probe (iter, accuracy) so the verdict can say NEW vs NOTHING NEW. | under `QE_HOME_DIR` |

## Statistics (compute host: qe-stats.sh)

| Variable | Meaning | Default |
|---|---|---|
| `QE_THR` | The convergence threshold the projections aim at (Ry). | 1.0E-06 |
| `QE_LOG`, `QE_HOME_DIR` | as above | |

## Restart playbook conventions (docs/restart.md)

`QE_IN` (the input file) and `QE_OUTDIR` (absolute, on the host) are
defined in the [restart playbook](restart.md); they follow the same
rules: absolute paths for anything that lives for days, `setsid nohup`
over SSH.

`prusti-view.sh` reads no variables at all: it is deliberately dumb,
cd-s to its own directory and runs `prusti-analyze.sh` once a minute.
