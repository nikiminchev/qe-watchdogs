# Convergence forecasting: reading the end of an SCF run

Companion to the [variable reference](variables.md) and the [restart
playbook](restart.md). Up: the [README](../README.md).

The analyzer (`prusti-analyze.sh`) reports **ρ**: the orders of
magnitude of SCF-accuracy improvement per iteration,
log10(acc_prev / acc_now). ρ is not a scoreboard — it is the raw
material for the only question anyone actually asks during a long run:
**"when does this finish?"**

## The forecast rule

1. Compute remaining orders: `R = log10(acc_now / conv_thr)`.
2. Estimate ρ honestly: the last 3–5 iterations, not the best one.
3. Iterations to go: `R / ρ`; time to go: multiply by the mean Δt.

That's the whole method. The value is in what it refuses to do:

- **Never extrapolate from one point.** A single ρ=0.5 promises an
  hour; a regime of 0.18 promises four. n ≥ 3 before the forecast
  earns a clock time.
- **Correct out loud on every new iteration.** A forecast that is
  silently revised is not a forecast, it is a narrative. The honest
  form publishes the correction: "22:45–23:15" becomes "23:10–23:40"
  when the tail flattens, and everyone can see why.
- **Name the flat tail for what it is.** ρ ≈ 0.04–0.08 late in a run is
  usually accumulation before a jump, not a stall — but it can also be
  the slow final mixing phase. The forecast widens; it does not pick a
  story.
- **The last order is the slowest.** Expect the ETA to slip once in the
  final 1–2 orders; the machine "polishes" precisely at the finish.

## Worked example (a real evening, sanitized)

Second SCF of a real interface relaxation; conv_thr = 1e-6; Δt ≈ 21.4
min. The forecast was corrected on every iteration, in front of the
user:

| iter | acc (Ry) | ρ | forecast at that point |
|---|---|---|---|
| 142 | 2.36e-5 | 0.20 | "final ~22:30–23:00" |
| 144 | 1.02e-5 | 0.17 | "one order left; ~22:45–23:15" |
| 146 | 6.13e-6 | 0.04 | "flat tail — widening, not stalling" |
| 149 | 2.38e-6 | 0.16 | "~23:10–23:40" |
| 150 | 1.54e-6 | 0.19 | "two verdicts left; by 23:30" |

Every correction moved the window for an honest reason visible in the
ρ column: the regime 0.17–0.20 was real until iteration 145; the flat
points 146–147 widened the window; the recovery 148–149 narrowed it
again. The forecast never jumped at the best or worst single point.

## The fork in the worked example (2026-12-29, step 2)

The tail went flat: over iterations 146-150 the improvement rate rho
fell to 0.04-0.21 and the corridor barely moved. A linear read of the
tail would predict "many more hours". The rule R/(rho x dt) did not
agree: it kept the last window at ~23:06-23:30.

Then came the jump after the flat tail: iteration 151 landed at
acc = 5.3e-7 with rho = 0.46, and the final verdict arrived at
23:30:54 (iteration 152, 3.3e-7) - in the middle of the predicted
window. The forecast was fulfilled; the flat tail was a pause, not a
plateau.

Lesson, now part of the method: when the tail is flat, do not
extrapolate linearly. Read R/(rho x dt) on every iteration and
correct honestly - the last order of magnitude is the slowest, and
it can hide a jump.

## What this is for

Not precision — honesty. An exact ETA for a chaotic SCF tail is not
available from outside the run; what is available is a **narrowing
window with published corrections**, which is enough to decide the only
real decisions of the night: when to sleep, when to keep the terminal
open, and whether a reboot before the finish is worth its cost (see the
restart playbook).
