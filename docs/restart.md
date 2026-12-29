# Restart playbook: compute host reboot & new runs

Companion to the [README](../README.md): what to run when the compute host
reboots, when `pw.x` dies, or when you start a new run. Written for the
same setup as the dogs themselves: `pw.x` on a remote host reached over
SSH, the watcher on your laptop. All names are variables — nothing here
knows your hostnames or directories.

Conventions (same as the README; every variable is defined in the [variable reference](variables.md)):

```bash
export QE_SSH_HOST=server        # the compute host
export QE_HOME=~/qe-run          # scripts + inputs live here
export QE_OUTDIR=/data/qe/run1   # absolute path, on the host
export QE_IN=relax.in            # input file, in $QE_HOME
export QE_LOG=relax.log          # appended, never truncated
```

## Step 0 — diagnose first, always

```bash
ssh $QE_SSH_HOST 'pgrep -x pw.x && echo ALIVE || echo DEAD; grep -c "convergence has been achieved" '$QE_HOME/$QE_LOG'; ls -la '$QE_OUTDIR'/*.save/charge-density.dat 2>/dev/null || echo "NO .save"'
```

- `ALIVE` → do nothing. `pw.x` does not notice the reboot of your laptop
  or a network blip; only its own death matters.
- `DEAD` → read the two numbers and pick a scenario below.

## Scenario A — a .save exists (warm restart)

The charge density is on disk (written at the last converged SCF).
Restart from it. Do NOT clean the outdir — the classic trap is the
opposite one: `restart_mode = 'restart'` against an EMPTY outdir falls
back to randomized atomic wavefunctions and you lose everything anyway.

```bash
ssh $QE_SSH_HOST 'cd '$QE_HOME' && sed -i "s/restart_mode *= *.from_scratch./restart_mode=\x27restart\x27/" '$QE_IN' && grep restart_mode '$QE_IN' && OMP_NUM_THREADS=16 setsid nohup pw.x -in '$QE_IN' >> '$QE_LOG' 2>&1 & echo START'
```

## Scenario B — no .save, or new geometry / more steps (cold restart)

Extract the last geometry, build a new input, archive and recreate the
outdir. The input needs: positions from the last `<atomic_structure>`
block in the outdir's `tmp/*.xml` (units: bohr), `restart_mode =
'from_scratch'`, an explicit `forc_conv_thr` if you care about it, and
absolute paths for everything that lives for days.

```bash
# 1. last geometry to a file
ssh $QE_SSH_HOST 'grep -o "<atomic_structure.*</atomic_structure>" '$QE_OUTDIR'/tmp/*.xml | tail -c 100000 > '$QE_HOME'/last-geometry.xml'
# 2. build the new input from it (manual or generator — half an hour of care, not a one-liner)
# 3. archive the old outdir, start clean
ssh $QE_SSH_HOST 'mv '$QE_OUTDIR' '$QE_OUTDIR'.bak-$(date +%m%d-%H%M) && mkdir -p '$QE_OUTDIR' && cd '$QE_HOME' && OMP_NUM_THREADS=16 setsid nohup pw.x -in '$QE_IN' >> '$QE_LOG' 2>&1 & echo START'
```

## Mandatory final step — the watcher stopped itself

By design, `prusti-watch.sh` writes a summary and exits when it sees a
dead `pw.x`. After any host-side relaunch, start it again on the laptop:

```bash
setsid nohup prusti-watch.sh >/dev/null 2>&1 &
```

## Starting a new run (template)

```bash
ssh $QE_SSH_HOST 'mkdir -p '$QE_OUTDIR' && cd '$QE_HOME' && OMP_NUM_THREADS=16 setsid nohup pw.x -in '$QE_IN' >> '$QE_LOG' 2>&1 & echo START'
```

## The two rules worth more than all the commands

1. **`setsid nohup` over SSH** — the process survives your connection.
2. **Absolute paths for anything that lives for days** — a relative
   `outdir` or `pseudo_dir` resolves against the wrong cwd the day you
   launch from a different directory.

## Cost accounting before you reboot

Mid-SCF, everything since the last converged cycle is in the air: a
reboot costs exactly the wall time of the unfinished SCF. After a
`convergence has been achieved` line, the `.save` is on disk and a
reboot costs ~nothing. If you can choose the moment — wait for the line.
